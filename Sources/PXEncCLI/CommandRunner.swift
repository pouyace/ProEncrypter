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
    private let pipedInput: () throws -> FileHandle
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
        self.pipedInput = pipedInput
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
        case .info(let files, let json):
            guard json else {
                return forEachSource(files) { source, _, name in print(name + ": " + (try InfoReport(file: name, source: source)).summary) }
            }
            // One array even for one file, so scripts parse every run the same way; files that
            // fail are reported on standard error and left out (the exit status is still 1).
            var reports: [InfoReport] = []
            let status = forEachSource(files) { source, _, name in reports.append(try InfoReport(file: name, source: source)) }
            print(JSONOutput.string(reports))
            return status
        case .encrypt(let files, let settings):
            return withSecrets(settings, confirming: true) { password, deriver in
                let encryptor = FileEncryptor(configuration: settings.securityLevel.configuration, keyDeriver: deriver)
                let log = OutputLog(writesJSON: settings.writesJSON, print: print)
                if let archiveName = settings.archiveName {
                    return log.finish(encryptArchive(files, named: archiveName, settings: settings, password: password, encryptor: encryptor, log: log))
                }
                if let inputName = settings.inputName {
                    return log.finish(encryptStandardInput(named: inputName, settings: settings, password: password, encryptor: encryptor, log: log))
                }
                return log.finish(forEach(files) { url in
                    guard !isDirectory(url) else { throw CLIError.folderNeedsArchive }
                    let output = try encryptor.encrypt(
                        fileAt: url,
                        into: outputDirectory(settings, for: url),
                        password: password,
                        options: settings.options,
                        progress: progressHandler(for: url)
                    )
                    finishProgress()
                    log.record(inputs: [url], output: output, line: url.lastPathComponent + " → " + output.path)
                })
            }
        case .decrypt(let files, let settings):
            return withSecrets(settings, confirming: false) { password, deriver in
                let decryptor = FileDecryptor(keyDeriver: deriver)
                let log = OutputLog(writesJSON: settings.writesJSON, print: print)
                return log.finish(forEachSource(files) { source, url, name in
                    if settings.writesToStandardOutput {
                        // Each chunk is authenticated before it is written; a damaged tail still
                        // exits with 1, so `pxenc decrypt --stdout a | b && …` stays safe to chain.
                        try decryptor.streamPlaintext(
                            source, password: password, entryPath: settings.selection?.first,
                            progress: progressHandler(label: name), to: writeOutput
                        )
                        finishProgress()
                        return
                    }
                    let output = try decryptor.decrypt(
                        source,
                        into: outputDirectory(settings, for: url),
                        password: password,
                        selection: settings.selection,
                        progress: progressHandler(label: name)
                    )
                    finishProgress()
                    log.record(inputs: [files == ["-"] ? nil : url], output: output, line: name + " → " + output.path)
                })
            }
        case .list(let files, let settings):
            return withSecrets(settings, confirming: false) { password, deriver in
                let decryptor = FileDecryptor(keyDeriver: deriver)
                var reports: [ListReport] = []
                let status = forEachSource(files) { source, _, name in
                    let entries = try decryptor.listArchive(source, password: password, progress: progressHandler(label: name))
                    finishProgress()
                    if settings.writesJSON {
                        reports.append(ListReport(file: name, entries: entries))
                    } else {
                        if files.count > 1 { print(name + ":") }
                        entries.forEach { print(Self.listing($0)) }
                    }
                }
                if settings.writesJSON { print(JSONOutput.string(reports)) }
                return status
            }
        case .armor(let files, let settings):
            // Blocks are separated by a blank line; with --json, one array of objects instead.
            var reports: [ArmorReport] = []
            let status = forEachSource(files) { source, _, name in
                let text = try TextArmor.block(forEncryptedData: try Self.readAll(source), style: settings.blockStyle)
                if settings.writesJSON {
                    reports.append(ArmorReport(file: name, style: settings.blockStyle.rawValue, text: text))
                } else {
                    print(text + (files.count > 1 ? "\n" : ""))
                }
            }
            if settings.writesJSON { print(JSONOutput.string(reports)) }
            return status
        case .unarmor(let files, let settings):
            let log = OutputLog(writesJSON: settings.writesJSON, print: print)
            let directory = settings.outputDirectory.map(resolve) ?? currentDirectory
            return log.finish(forEachSource(files) { source, url, name in
                let text = String(decoding: try Self.readAll(source), as: UTF8.self)
                let saved = try TextArmor.saveBlock(text, into: directory)
                log.record(inputs: [files == ["-"] ? nil : url], output: saved, line: name + " → " + saved.path)
            })
        case .verify(let files, let settings):
            return withSecrets(settings, confirming: false) { password, deriver in
                let decryptor = FileDecryptor(keyDeriver: deriver)
                var reports: [VerifyReport] = []
                let status = forEachSource(files) { source, _, name in
                    let info = try decryptor.verify(source, password: password, progress: progressHandler(label: name))
                    finishProgress()
                    if settings.writesJSON {
                        reports.append(VerifyReport(file: name, originalName: info.originalFileName, byteCount: info.originalByteCount))
                    } else {
                        print(name + ": OK (" + info.originalFileName + ", "
                            + ByteCountFormatter.string(fromByteCount: Int64(info.originalByteCount), countStyle: .file) + ")")
                    }
                }
                if settings.writesJSON { print(JSONOutput.string(reports)) }
                return status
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
        encryptor: FileEncryptor,
        log: OutputLog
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
            log.record(inputs: roots, output: output, line: "\(files.count) files → " + output.path)
            return 0
        } catch {
            finishProgress()
            printError("pxenc: " + name + ": " + Self.message(for: error))
            return 1
        }
    }

    /// The piped data is held in memory: the container stores the exact size before the bytes.
    private func encryptStandardInput(
        named name: String,
        settings: Invocation.Settings,
        password: String,
        encryptor: FileEncryptor,
        log: OutputLog
    ) -> Int32 {
        do {
            let output = try encryptor.encrypt(
                data: try pipedInput().readToEnd() ?? Data(),
                named: name,
                into: settings.outputDirectory.map(resolve) ?? currentDirectory,
                password: password,
                options: settings.options,
                progress: progressHandler(label: name)
            )
            finishProgress()
            log.record(inputs: [nil], output: output, line: "standard input → " + output.path)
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

    private func outputDirectory(_ settings: Invocation.Settings, for url: URL) -> URL {
        settings.outputDirectory.map { resolve($0) } ?? url.deletingLastPathComponent()
    }

    private func resolve(_ path: String) -> URL {
        URL(fileURLWithPath: (path as NSString).expandingTildeInPath, relativeTo: currentDirectory).standardizedFileURL
    }

    /// `forEach` for encrypted inputs: "-" (which the parser lets appear only on its own) is
    /// the piped input. `name` labels results and progress; the URL places outputs (for "-",
    /// in the working folder).
    private func forEachSource(_ files: [String], _ work: (EncryptedSource, URL, String) throws -> Void) -> Int32 {
        forEach(files) { url in
            if files == ["-"] {
                try work(.handle(try pipedInput()), url, "standard input")
            } else {
                try work(.file(url), url, url.lastPathComponent)
            }
        }
    }

    /// Whole inputs for armor and unarmor; a block is at most about 1.4 MB, so memory is fine.
    private static func readAll(_ source: EncryptedSource) throws -> Data {
        switch source {
        case .file(let url):
            // Refused before reading. Disguised text takes up to ~4 bytes per encrypted byte (emoji).
            if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, UInt64(size) > 8 * TextArmor.maximumFileByteCount {
                throw EncryptionError.tooLargeForTextBlock(limit: TextArmor.maximumFileByteCount)
            }
            return try Data(contentsOf: url)
        case .handle(let handle):
            defer { try? handle.close() }
            return try handle.readToEnd() ?? Data()
        }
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
