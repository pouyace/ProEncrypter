import EncryptionCore
import Foundation

/// A parsed `pxenc` command line. Parsing is pure, so every rule below is unit tested.
public enum Invocation: Equatable {
    case encrypt(files: [String], settings: Settings)
    case decrypt(files: [String], settings: Settings)
    case verify(files: [String], settings: Settings)
    /// `json`: one machine-readable array instead of a line per file (`--json`).
    case info(files: [String], json: Bool)
    case list(files: [String], settings: Settings)
    /// Prints small `.pxenc` files as text blocks (`--style` picks how they look).
    case armor(files: [String], settings: Settings)
    /// Saves text blocks, in any style, as `.pxenc` files again.
    case unarmor(files: [String], settings: Settings)
    case help
    case version
    /// Prints a completion script: `eval "$(pxenc completion zsh)"` in ~/.zshrc.
    case completion(shell: String)

    public struct Settings: Equatable {
        public var outputDirectory: String?
        public var keyfile: String?
        /// Read the password from standard input (for scripts) instead of the terminal.
        public var readsPasswordFromStandardInput = false
        public var securityLevel: SecurityLevel = .standard
        /// Encrypt everything (folders included) into one archive with this name.
        public var archiveName: String?
        /// Decrypt only these archive entries or folders (`--only`, repeatable).
        public var selection: Set<String>?
        /// Write the one decrypted file to standard output instead of next to it (`--stdout`).
        public var writesToStandardOutput = false
        /// The name stored for data read from standard input (`encrypt - --name x`).
        public var inputName: String?
        /// Print JSON for scripts (`--json` on every command).
        public var writesJSON = false
        /// How `armor` writes blocks (`--style`).
        public var blockStyle: BlockStyle = .block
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
        case "completion":
            guard arguments.count == 2, arguments[1] == "zsh" else {
                throw UsageError("Completion is available for zsh: pxenc completion zsh")
            }
            return .completion(shell: "zsh")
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
            case .only:
                let path = try value().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                guard !path.isEmpty else { throw UsageError("--only needs a file or folder inside the archive.") }
                settings.selection = (settings.selection ?? []).union([path])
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
            case .stdout: settings.writesToStandardOutput = true
            case .json: settings.writesJSON = true
            case .style:
                let style = try value()
                guard let parsed = BlockStyle(rawValue: style.lowercased()) else {
                    throw UsageError("Unknown style '\(style)'. Use block, words, emoji or persian.")
                }
                settings.blockStyle = parsed
            case .name:
                let name = try value()
                guard !name.isEmpty, !name.contains("/") else { throw UsageError("--name needs a plain file name, like 'notes.txt'.") }
                settings.inputName = name
            }
        }
        guard !files.isEmpty else { throw UsageError("No files given.") }
        if settings.writesToStandardOutput { try validateStandardOutput(files: files, settings: settings) }
        try validateStandardInput(files: files, settings: settings, kind: kind)

        switch kind {
        case .encrypt: return .encrypt(files: files, settings: settings)
        case .decrypt: return .decrypt(files: files, settings: settings)
        case .verify: return .verify(files: files, settings: settings)
        case .info: return .info(files: files, json: settings.writesJSON)
        case .list: return .list(files: files, settings: settings)
        case .armor: return .armor(files: files, settings: settings)
        case .unarmor: return .unarmor(files: files, settings: settings)
        }
    }

    /// A pipe carries one file: one input, no folder, and at most one archive entry.
    private static func validateStandardOutput(files: [String], settings: Invocation.Settings) throws {
        guard files.count == 1 else { throw UsageError("--stdout takes exactly one file.") }
        guard settings.outputDirectory == nil else { throw UsageError("--stdout and --output cannot be used together.") }
        guard !settings.writesJSON else { throw UsageError("--stdout and --json cannot be used together.") }
        guard (settings.selection?.count ?? 0) <= 1 else {
            throw UsageError("--stdout writes one file: give at most one --only.")
        }
    }

    /// "-" reads from a pipe, so it stands alone and leaves standard input to the data (the
    /// password comes from the terminal). Encrypting also needs a name to store; decrypt,
    /// verify, list and armor read an encrypted file from it, unarmor a text block.
    private static func validateStandardInput(files: [String], settings: Invocation.Settings, kind: CommandKind) throws {
        guard files.contains("-") else {
            if settings.inputName != nil { throw UsageError("--name is only for data read from standard input ('-').") }
            return
        }
        guard files == ["-"] else { throw UsageError("'-' (standard input) cannot be mixed with files.") }
        guard kind != .encrypt || settings.inputName != nil else {
            throw UsageError("Name the data from standard input with --name, like --name notes.txt.")
        }
        guard !settings.readsPasswordFromStandardInput else {
            throw UsageError("Standard input holds the data; the password is asked at the terminal instead of --password-stdin.")
        }
        guard settings.archiveName == nil, !settings.options.removesOriginal else {
            throw UsageError("--archive and --remove-original need files, not standard input.")
        }
    }

    public static let usage = """
    Usage: pxenc <command> [options] <file>...
           pxenc encrypt [options] --name <name> -      (encrypt what is piped in)
           pxenc decrypt|verify|list|info|armor [options] -   (read the encrypted file from a pipe)
           pxenc unarmor [options] -                   (read a text block from a pipe)

    Commands:
      encrypt   Lock files into .pxenc files next to them (or in --output)
      decrypt   Restore the original files from .pxenc files
      verify    Check the password and every byte, writing nothing
      info      Show what the clear header says (no password needed)
      list      Show the files inside an archive (needs the password; writes nothing)
      armor     Print a small .pxenc file (up to 1 MB) as a text block to paste anywhere
      unarmor   Save text blocks (from files, or piped in) as .pxenc files again

    Options:
      -o, --output <folder>   Where to write the results (encrypt, decrypt, unarmor)
      -k, --keyfile <file>    Also require this keyfile (encrypt, decrypt, verify)
          --password-stdin    Read the password from standard input instead of the terminal
          --level <level>     standard (default), high or maximum (encrypt)
          --archive <name>    Put every file, and everything in folders, into one <name>.pxbundle.pxenc (encrypt)
          --only <path>       Restore only this file or folder of an archive; repeatable (decrypt)
          --stdout            Write the decrypted file to standard output; for an archive, name one
                              file with --only (decrypt)
          --name <name>       The file name to store for data piped in with '-' (encrypt)
          --hide-name         Give the encrypted file a random name (encrypt)
          --hide-size         Pad so the exact size is hidden (encrypt)
          --remove-original   Move originals to the Trash once the result verifies (encrypt)
          --style <style>     block (default), words, emoji or persian: how the block looks (armor)
          --json              Print a JSON array, one object per file, for scripts
      -h, --help              Show this help
      -V, --version           Show the version

    Tab completion in zsh: add  eval "$(pxenc completion zsh)"  to ~/.zshrc

    Exit status: 0 when every file succeeded, 1 when any failed, 2 for a usage error.
    """

    /// zsh completion built from the same tables the parser uses, so the two cannot drift apart.
    public static var zshCompletion: String {
        let commands = CommandKind.allCases.map { "'\($0.rawValue):\($0.summary)'" }.joined(separator: " ")
        let cases = CommandKind.allCases.map { command -> String in
            let specs = Option.allCases.filter { $0.isAllowed(for: command) }.map(\.zshSpec)
            return "    (\(command.rawValue)) _arguments \(specs.joined(separator: " ")) '*:file:_files' ;;"
        }.joined(separator: "\n")
        return """
        #compdef pxenc
        _pxenc() {
          if (( CURRENT == 2 )); then
            local -a commands
            commands=(\(commands))
            _describe 'command' commands
            return
          fi
          words=(${words[2,-1]}); (( CURRENT-- ))
          case ${words[1]} in
        \(cases)
          esac
        }
        compdef _pxenc pxenc
        """
    }

    private enum CommandKind: String, CaseIterable {
        case encrypt, decrypt, verify, info, list, armor, unarmor

        var summary: String {
            switch self {
            case .encrypt: return "Lock files into .pxenc files"
            case .decrypt: return "Restore the original files"
            case .verify: return "Check the password and every byte"
            case .info: return "Show the clear header"
            case .list: return "Show the files inside an archive"
            case .armor: return "Print a small encrypted file as a text block"
            case .unarmor: return "Save text blocks as encrypted files"
            }
        }
    }

    private enum Option: CaseIterable {
        case output, keyfile, passwordStdin, level, archive, only, stdout, name, hideName, hideSize, removeOriginal, json, style

        init?(name: String) {
            switch name {
            case "-o", "--output": self = .output
            case "-k", "--keyfile": self = .keyfile
            case "--password-stdin": self = .passwordStdin
            case "--level": self = .level
            case "--archive": self = .archive
            case "--only": self = .only
            case "--stdout": self = .stdout
            case "--name": self = .name
            case "--hide-name": self = .hideName
            case "--hide-size": self = .hideSize
            case "--remove-original": self = .removeOriginal
            case "--json": self = .json
            case "--style": self = .style
            default: return nil
            }
        }

        var takesValue: Bool { [.output, .keyfile, .level, .archive, .only, .name, .style].contains(self) }

        /// An `_arguments` spec, e.g. `'(-o --output)'{-o,--output}'[Where to write]:folder:_files -/'`.
        var zshSpec: String {
            switch self {
            case .output: return "'(-o --output)'{-o,--output}'[Where to write the results]:folder:_files -/'"
            case .keyfile: return "'(-k --keyfile)'{-k,--keyfile}'[Also require this keyfile]:keyfile:_files'"
            case .passwordStdin: return "'--password-stdin[Read the password from standard input]'"
            case .level: return "'--level[Security level]:level:(standard high maximum)'"
            case .archive: return "'--archive[Put everything into one archive]:name:'"
            case .only: return "'*--only[Restore only this file or folder of the archive]:path:'"
            case .stdout: return "'--stdout[Write the decrypted file to standard output]'"
            case .name: return "'--name[File name to store for data piped in with -]:name:'"
            case .hideName: return "'--hide-name[Give the result a random name]'"
            case .hideSize: return "'--hide-size[Pad so the exact size is hidden]'"
            case .removeOriginal: return "'--remove-original[Move originals to the Trash after verifying]'"
            case .json: return "'--json[Print JSON for scripts]'"
            case .style: return "'--style[How the block looks]:style:(block words emoji persian)'"
            }
        }

        func isAllowed(for command: CommandKind) -> Bool {
            switch self {
            case .output: return [.encrypt, .decrypt, .unarmor].contains(command)
            // armor and unarmor only re-write ciphertext, so they never need the secrets.
            case .keyfile, .passwordStdin: return [.encrypt, .decrypt, .verify, .list].contains(command)
            case .style: return command == .armor
            case .level, .archive, .name, .hideName, .hideSize, .removeOriginal: return command == .encrypt
            case .only, .stdout: return command == .decrypt
            case .json: return true
            }
        }
    }
}
