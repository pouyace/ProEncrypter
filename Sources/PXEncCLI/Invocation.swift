import EncryptionCore
import Foundation

/// A parsed `pxenc` command line. Parsing is pure, so every rule below is unit tested.
public enum Invocation: Equatable {
    case encrypt(files: [String], settings: Settings)
    case decrypt(files: [String], settings: Settings)
    case verify(files: [String], settings: Settings)
    case info(files: [String])
    case help
    case version

    public struct Settings: Equatable {
        public var outputDirectory: String?
        public var keyfile: String?
        /// Read the password from standard input (for scripts) instead of the terminal.
        public var readsPasswordFromStandardInput = false
        public var securityLevel: SecurityLevel = .standard
        /// Encrypt everything (folders included) into one archive with this name.
        public var archiveName: String?
        public var options = EncryptionOptions()

        public init() {}
    }
}

/// A command line that cannot be run; printed with a pointer to `--help`.
public struct UsageError: Error, Equatable, CustomStringConvertible {
    public let description: String

    init(_ description: String) {
        self.description = description
    }
}

public enum ArgumentParser {
    public static func parse(_ arguments: [String]) throws -> Invocation {
        guard let command = arguments.first else { return .help }
        switch command {
        case "-h", "--help", "help": return .help
        case "-V", "--version": return .version
        default: break
        }
        guard let kind = CommandKind(rawValue: command) else {
            throw UsageError("Unknown command '\(command)'.")
        }

        var files: [String] = []
        var settings = Invocation.Settings()
        var remaining = arguments.dropFirst()
        var onlyFilesFollow = false

        while let argument = remaining.popFirst() {
            guard !onlyFilesFollow, argument.hasPrefix("-"), argument != "-" else {
                files.append(argument)
                continue
            }
            if argument == "--" {
                onlyFilesFollow = true
                continue
            }
            // "--output=dir" and "--output dir" are the same.
            let parts = argument.split(separator: "=", maxSplits: 1).map(String.init)
            let name = parts[0]
            func value() throws -> String {
                if parts.count == 2 { return parts[1] }
                guard let next = remaining.popFirst() else { throw UsageError("\(name) needs a value.") }
                return next
            }
            guard let option = Option(name: name) else { throw UsageError("Unknown option '\(name)'.") }
            guard option.isAllowed(for: kind) else { throw UsageError("\(name) cannot be used with \(kind.rawValue).") }
            if !option.takesValue, parts.count == 2 { throw UsageError("\(name) does not take a value.") }

            switch option {
            case .output: settings.outputDirectory = try value()
            case .archive:
                let name = try value()
                guard !name.isEmpty, !name.contains("/") else { throw UsageError("--archive needs a plain name, like 'Photos'.") }
                settings.archiveName = name
            case .keyfile: settings.keyfile = try value()
            case .passwordStdin: settings.readsPasswordFromStandardInput = true
            case .level:
                let level = try value()
                guard let parsed = SecurityLevel(rawValue: level.lowercased()) else {
                    throw UsageError("Unknown level '\(level)'. Use standard, high or maximum.")
                }
                settings.securityLevel = parsed
            case .hideName: settings.options.hidesFileName = true
            case .hideSize: settings.options.hidesFileSize = true
            case .removeOriginal: settings.options.removesOriginal = true
            }
        }
        guard !files.isEmpty else { throw UsageError("No files given.") }

        switch kind {
        case .encrypt: return .encrypt(files: files, settings: settings)
        case .decrypt: return .decrypt(files: files, settings: settings)
        case .verify: return .verify(files: files, settings: settings)
        case .info: return .info(files: files)
        }
    }

    public static let usage = """
    Usage: pxenc <command> [options] <file>...

    Commands:
      encrypt   Lock files into .pxenc files next to them (or in --output)
      decrypt   Restore the original files from .pxenc files
      verify    Check the password and every byte, writing nothing
      info      Show what the clear header says (no password needed)

    Options:
      -o, --output <folder>   Where to write the results (encrypt, decrypt)
      -k, --keyfile <file>    Also require this keyfile (encrypt, decrypt, verify)
          --password-stdin    Read the password from standard input instead of the terminal
          --level <level>     standard (default), high or maximum (encrypt)
          --archive <name>    Put every file, and everything in folders, into one <name>.pxbundle.pxenc (encrypt)
          --hide-name         Give the encrypted file a random name (encrypt)
          --hide-size         Pad so the exact size is hidden (encrypt)
          --remove-original   Move originals to the Trash once the result verifies (encrypt)
      -h, --help              Show this help
      -V, --version           Show the version

    Exit status: 0 when every file succeeded, 1 when any failed, 2 for a usage error.
    """

    private enum CommandKind: String {
        case encrypt, decrypt, verify, info
    }

    private enum Option {
        case output, keyfile, passwordStdin, level, archive, hideName, hideSize, removeOriginal

        init?(name: String) {
            switch name {
            case "-o", "--output": self = .output
            case "-k", "--keyfile": self = .keyfile
            case "--password-stdin": self = .passwordStdin
            case "--level": self = .level
            case "--archive": self = .archive
            case "--hide-name": self = .hideName
            case "--hide-size": self = .hideSize
            case "--remove-original": self = .removeOriginal
            default: return nil
            }
        }

        var takesValue: Bool { [.output, .keyfile, .level, .archive].contains(self) }

        func isAllowed(for command: CommandKind) -> Bool {
            switch self {
            case .output: return command == .encrypt || command == .decrypt
            case .keyfile, .passwordStdin: return command != .info
            case .level, .archive, .hideName, .hideSize, .removeOriginal: return command == .encrypt
            }
        }
    }
}
