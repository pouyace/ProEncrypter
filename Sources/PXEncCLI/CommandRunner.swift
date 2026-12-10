import EncryptionCore
import Foundation

/// Where passwords come from: the terminal without echo, standard input, or a test double.
public protocol PasswordReading {
    /// `nil` when nothing can be read (no terminal, end of input).
    func readPassword(prompt: String) -> String?
}

/// Runs a parsed invocation with the core engine, one file after another. A failing file is
/// reported and the rest continue; the exit status says whether everything succeeded.
public struct CommandRunner {
    public static let version = "1.0.0"

    private let terminal: PasswordReading
    private let standardInput: PasswordReading
    private let baseDeriver: KeyDeriving
    private let currentDirectory: URL
    private let print: (String) -> Void
    private let printError: (String) -> Void
    /// Raw bytes for `--stdout`; result lines never go here, so the pipe holds only the file.
    private let writeOutput: (Data) -> Void
    /// What is piped in, for `encrypt -` and `decrypt -`.
    private let standardInput: () throws -> FileHandle
    private let progress: ProgressDisplay?

    public init(
        terminal: PasswordReading,
        standardInput: PasswordReading,
        baseDeriver: KeyDeriving = PBKDF2KeyDeriver(),
        currentDirectory: URL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true),
        print: @escaping (String) -> Void,
        printError: @escaping (String) -> Void,
        writeOutput: @escaping (Data) -> Void = { FileHandle.standardOutput.write($0) },
        pipedInput: @escaping () throws -> FileHandle = { FileHandle.standardInput },
        progress: ProgressDisplay? = nil
    ) {
        self.writeOutput = writeOutput
        self.standardInput = pipedInput
        self.progress = progress
        self.terminal = terminal
        self.standardInput = standardInput
        self.baseDeriver = baseDeriver
        // A base URL without a trailing slash would resolve "note.txt" next to the folder, not in it.
        self.currentDirectory = URL(fileURLWithPath: currentDirectory.path, isDirectory: true)
        self.print = print
        self.printError = printError
    }

    public func run(_ invocation: Invocation) -> Int32 {
        switch invocation {
        case .help:
            print(ArgumentParser.usage)
            return 0
        case .version:
            print("pxenc " + Self.version)
            return 0
        case .completion:
            print(ArgumentParser.zshCompletion)
            return 0
        case .info(let files):
            return forEach(files) { url in print(url.lastPathComponent + ": " + (try describe(url))) }
        case .encrypt(let files, let settings):
            return withSecrets(settings, confirming: true) { password, deriver in
                let encryptor = FileEncryptor(configuration: settings.securityLevel.configuration, keyDeriver: deriver)
                if let archiveName = settings.archiveName {
                    return encryptArchive(files, named: archiveName, settings: settings, password: password, encryptor: encryptor)
                }
                if let inputName = settings.inputName {
                    return encryptStandardInput(named: inputName, settings: settings, password: password, encryptor: encryptor)
                }
                return forEach(files) { url in
                    guard !isDirectory(url) else { throw CLIError.folderNeedsArchive }
                    let output = try encryptor.encrypt(
                        fileAt: url,
                        into: outputDirectory(settings, for: url),
                        password: password,
                        options: settings.options,
                        progress: progressHandler(for: url)
                    )
                    finishProgress()
                    print(url.lastPathComponent + " → " + output.path)
                }
            }
        case .decrypt(let files, let settings):
            return withSecrets(settings, confirming: false) { password, deriver in
                let decryptor = FileDecryptor(keyDeriver: deriver)
                if settings.writesToStandardOutput {
                    // Each chunk is authenticated before it is written; a damaged tail still
                    // exits with 1, so `pxenc decrypt --stdout a | b && …` stays safe to chain.
                    return forEach(files) { url in
                        let progress = progressHandler(for: url)
                        if isStandardInput(files) {
                            try decryptor.streamPlaintext(
                                reading: try standardInput(), password: password,
                                entryPath: settings.selection?.first, progress: progress, to: writeOutput
                            )
                        } else {
                            try decryptor.streamPlaintext(
                                fileAt: url, password: password,
                                entryPath: settings.selection?.first, progress: progress, to: writeOutput
                            )
                        }
                        finishProgress()
                    }
                }
                if isStandardInput(files) {
                    return forEach(files) { _ in
                        let output = try decryptor.decrypt(
                            reading: try standardInput(),
                            into: settings.outputDirectory.map(resolve) ?? currentDirectory,
                            password: password,
                            selection: settings.selection,
                            progress: progressHandler(label: "standard input")
                        )
                        finishProgress()
                        print("standard input → " + output.path)
                    }
                }
                return forEach(files) { url in
                    let output = try decryptor.decrypt(
                        fileAt: url,
                        into: outputDirectory(settings, for: url),
                        password: password,
                        selection: settings.selection,
                        progress: progressHandler(for: url)
                    )
                    finishProgress()
                    print(url.lastPathComponent + " → " + output.path)
                }
            }
        case .list(let files, let settings):
            return withSecrets(settings, confirming: false) { password, deriver in
                let decryptor = FileDecryptor(keyDeriver: deriver)
                return forEach(files) { url in
                    let entries = try decryptor.listArchive(fileAt: url, password: password, progress: progressHandler(for: url))
                    finishProgress()
                    if files.count > 1 { print(url.lastPathComponent + ":") }
                    entries.forEach { print(Self.listing($0)) }
                }
            }
        case .verify(let files, let settings):
            return withSecrets(settings, confirming: false) { password, deriver in
                let decryptor = FileDecryptor(keyDeriver: deriver)
                return forEach(files) { url in
                    let info = try decryptor.verify(fileAt: url, password: password, progress: progressHandler(for: url))
                    finishProgress()
                    print(url.lastPathComponent + ": OK (" + info.originalFileName + ", "
                        + ByteCountFormatter.string(fromByteCount: Int64(info.originalByteCount), countStyle: .file) + ")")
                }
            }
        }
    }

    // MARK: - Steps

    /// Reads the password (twice when encrypting at a terminal) and the keyfile, then runs `body`.
    private func withSecrets(_ settings: Invocation.Settings, confirming: Bool, body: (String, KeyDeriving) -> Int32) -> Int32 {
        do {
            let keyfile = try settings.keyfile.map { try Keyfile(contentsOf: resolve($0)) }
            let password = try readPassword(settings, confirming: confirming)
            return body(password, keyDeriver(keyfile: keyfile, base: baseDeriver))
        } catch {
            printError("pxenc: " + Self.message(for: error))
            return 1
        }
    }

    private func readPassword(_ settings: Invocation.Settings, confirming: Bool) throws -> String {
        if settings.readsPasswordFromStandardInput {
            guard let password = standardInput.readPassword(prompt: ""), !password.isEmpty else {
                throw CLIError.noPassword
            }
            return password
        }
        guard let password = terminal.readPassword(prompt: "Password: ") else { throw CLIError.noTerminal }
        guard !password.isEmpty else { throw CLIError.noPassword }
        if confirming, terminal.readPassword(prompt: "Repeat password: ") != password {
            throw CLIError.passwordsDiffer
        }
        return password
    }

    /// One archive of every file, with folders expanded (hidden files and package contents skipped).
    private func encryptArchive(
        _ paths: [String],
        named name: String,
        settings: Invocation.Settings,
        password: String,
        encryptor: FileEncryptor
    ) -> Int32 {
        let roots = paths.map(resolve)
        let missing = roots.filter { !FileManager.default.fileExists(atPath: $0.path) }
        guard missing.isEmpty else {
            missing.forEach { printError("pxenc: " + $0.path + ": No such file or folder.") }
            return 1
        }
        let files = FileCollector.collectFiles(from: roots)
        guard !files.isEmpty else {
            printError("pxenc: " + CLIError.nothingToArchive.localizedDescription)
            return 1
        }
        do {
            let directory = settings.outputDirectory.map(resolve) ?? currentDirectory
            let output = try encryptor.encryptBundle(
                files: files,
                named: name,
                into: directory,
                password: password,
                options: settings.options,
                progress: progressHandler(label: name)
            )
            finishProgress()
            print("\(files.count) files → " + output.path)
            return 0
        } catch {
            finishProgress()
            printError("pxenc: " + name + ": " + Self.message(for: error))
            return 1
        }
    }

    /// The piped data is held in memory: the container stores the exact size before the bytes.
    private func encryptStandardInput(named name: String, settings: Invocation.Settings, password: String, encryptor: FileEncryptor) -> Int32 {
        do {
            let output = try encryptor.encrypt(
                data: try standardInput().readToEnd() ?? Data(),
                named: name,
                into: settings.outputDirectory.map(resolve) ?? currentDirectory,
                password: password,
                options: settings.options,
                progress: progressHandler(label: name)
            )
            finishProgress()
            print("standard input → " + output.path)
            return 0
        } catch {
            finishProgress()
            printError("pxenc: " + name + ": " + Self.message(for: error))
            return 1
        }
    }

    private func progressHandler(for url: URL) -> ProgressHandler? {
        progressHandler(label: url.lastPathComponent)
    }

    private func progressHandler(label: String) -> ProgressHandler? {
        guard let progress else { return nil }
        return { fraction in progress.update(label: label, fraction: fraction) }
    }

    private func finishProgress() {
        progress?.finish()
    }

    /// Runs `work` for every file; returns 1 if any failed, after trying them all.
    private func forEach(_ files: [String], _ work: (URL) throws -> Void) -> Int32 {
        var failed = false
        for file in files {
            let url = resolve(file)
            do {
                try work(url)
            } catch {
                finishProgress()
                failed = true
                printError("pxenc: " + file + ": " + Self.message(for: error))
            }
        }
        return failed ? 1 : 0
    }

    private func describe(_ url: URL) throws -> String {
        guard let header = EncryptedFileInspector.header(at: url) else { throw EncryptionError.notAnEncryptedFile }
        let iterations = header.keyDerivation.iterations
        let level = SecurityLevel(iterations: iterations).map { $0.rawValue } ?? "below standard"
        return "format v\(header.version), \(level) security (\(iterations) PBKDF2 iterations), "
            + (header.requiresKeyfile ? "needs a keyfile" : "password only")
    }

    private func outputDirectory(_ settings: Invocation.Settings, for url: URL) -> URL {
        settings.outputDirectory.map { resolve($0) } ?? url.deletingLastPathComponent()
    }

    private func resolve(_ path: String) -> URL {
        URL(fileURLWithPath: (path as NSString).expandingTildeInPath, relativeTo: currentDirectory).standardizedFileURL
    }

    /// The parser lets "-" appear only on its own.
    private func isStandardInput(_ files: [String]) -> Bool {
        files == ["-"]
    }

    private func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
    }

    /// "   1.2 MB  Day 1/beach.jpg": sizes right-aligned so the paths line up.
    static func listing(_ entry: ArchiveEntry) -> String {
        let size = ByteCountFormatter.string(fromByteCount: Int64(clamping: entry.byteCount), countStyle: .file)
        return String(repeating: " ", count: max(0, 10 - size.count)) + size + "  " + entry.path
    }

    private static func message(for error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}

enum CLIError: LocalizedError {
    case noTerminal, noPassword, passwordsDiffer, folderNeedsArchive, nothingToArchive

    var errorDescription: String? {
        switch self {
        case .noTerminal: return "No terminal to ask for the password. Use --password-stdin in scripts."
        case .noPassword: return "No password given."
        case .passwordsDiffer: return "The passwords do not match."
        case .folderNeedsArchive: return "This is a folder. Use --archive <name> to encrypt it into one file."
        case .nothingToArchive: return "No files to put in the archive (hidden files are skipped)."
        }
    }
}
