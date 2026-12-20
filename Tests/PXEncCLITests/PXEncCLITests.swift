import CryptoKit
import EncryptionCore
import XCTest
@testable import PXEncCLI

final class ArgumentParserTests: XCTestCase {
    func testHelpAndVersion() throws {
        XCTAssertEqual(try ArgumentParser.parse([]), .help)
        XCTAssertEqual(try ArgumentParser.parse(["--help"]), .help)
        XCTAssertEqual(try ArgumentParser.parse(["-V"]), .version)
    }

    func testEncryptWithEveryOption() throws {
        let invocation = try ArgumentParser.parse([
            "encrypt", "a.jpg", "--output=out", "-k", "my.key", "--level", "High",
            "--hide-name", "--hide-size", "--remove-original", "--password-stdin", "--", "-odd name.txt"
        ])
        var settings = Invocation.Settings()
        settings.outputDirectory = "out"
        settings.keyfile = "my.key"
        settings.securityLevel = .high
        settings.options = EncryptionOptions(hidesFileName: true, removesOriginal: true, hidesFileSize: true)
        settings.readsPasswordFromStandardInput = true
        XCTAssertEqual(invocation, .encrypt(files: ["a.jpg", "-odd name.txt"], settings: settings))
    }

    func testZshCompletionCoversEveryCommandAndItsOptions() throws {
        XCTAssertEqual(try ArgumentParser.parse(["completion", "zsh"]), .completion(shell: "zsh"))
        XCTAssertThrowsError(try ArgumentParser.parse(["completion", "fish"]))
        let script = ArgumentParser.zshCompletion
        XCTAssertTrue(script.hasPrefix("#compdef pxenc"))
        for command in ["encrypt", "decrypt", "verify", "info"] {
            XCTAssertTrue(script.contains("(\(command)) _arguments"), command)
        }
        let encryptLine = try XCTUnwrap(script.split(separator: "\n").first { $0.contains("(encrypt) _arguments") })
        XCTAssertTrue(encryptLine.contains("--archive") && encryptLine.contains("(standard high maximum)"))
        let infoLine = try XCTUnwrap(script.split(separator: "\n").first { $0.contains("(info) _arguments") })
        XCTAssertFalse(infoLine.contains("--keyfile"), "Only options the parser accepts are offered")
    }

    func testUsageErrors() {
        let cases: [([String], String)] = [
            (["shred", "a"], "Unknown command 'shred'."),
            (["encrypt"], "No files given."),
            (["encrypt", "a", "--colour"], "Unknown option '--colour'."),
            (["decrypt", "a.pxenc", "--level", "high"], "--level cannot be used with decrypt."),
            (["info", "a.pxenc", "-k", "x"], "-k cannot be used with info."),
            (["decrypt", "a.pxenc", "--stdout", "--json"], "--stdout and --json cannot be used together."),
            (["info", "a.pxenc", "--json=yes"], "--json does not take a value."),
            (["armor", "a.pxenc", "--style", "morse"], "Unknown style 'morse'. Use block, words, emoji or persian."),
            (["encrypt", "a", "--style", "emoji"], "--style cannot be used with encrypt."),
            (["armor", "a.pxenc", "--password-stdin"], "--password-stdin cannot be used with armor."),
            (["unarmor", "block.txt", "-k", "x"], "-k cannot be used with unarmor."),
            (["encrypt", "a", "--output"], "--output needs a value."),
            (["encrypt", "a", "--hide-name=yes"], "--hide-name does not take a value."),
            (["encrypt", "a", "--level", "extreme"], "Unknown level 'extreme'. Use standard, high or maximum."),
            (["encrypt", "a", "--archive", "a/b"], "--archive needs a plain name, like 'Photos'."),
            (["decrypt", "a.pxenc", "--archive", "x"], "--archive cannot be used with decrypt."),
            (["decrypt", "a.pxenc", "b.pxenc", "--stdout"], "--stdout takes exactly one file."),
            (["decrypt", "a.pxenc", "--stdout", "-o", "x"], "--stdout and --output cannot be used together."),
            (["decrypt", "a.pxenc", "--stdout", "--only", "x", "--only", "y"], "--stdout writes one file: give at most one --only."),
            (["encrypt", "a", "--stdout"], "--stdout cannot be used with encrypt."),
            (["encrypt", "-"], "Name the data from standard input with --name, like --name notes.txt."),
            (["encrypt", "-", "a", "--name", "x"], "'-' (standard input) cannot be mixed with files."),
            (["encrypt", "a", "--name", "x"], "--name is only for data read from standard input ('-')."),
            (["encrypt", "-", "--name", "x", "--password-stdin"], "Standard input holds the data; the password is asked at the terminal instead of --password-stdin."),
            (["encrypt", "-", "--name", "x", "--archive", "A"], "--archive and --remove-original need files, not standard input."),
            (["encrypt", "-", "--name", "a/b"], "--name needs a plain file name, like 'notes.txt'."),
            (["decrypt", "a.pxenc", "--name", "x"], "--name cannot be used with decrypt."),
            (["decrypt", "-", "--password-stdin"], "Standard input holds the data; the password is asked at the terminal instead of --password-stdin."),
            (["decrypt", "-", "a.pxenc"], "'-' (standard input) cannot be mixed with files.")
        ]
        for (arguments, message) in cases {
            XCTAssertThrowsError(try ArgumentParser.parse(arguments), arguments.joined(separator: " ")) {
                XCTAssertEqual(($0 as? UsageError)?.description, message)
            }
        }
    }
}

final class CommandRunnerTests: XCTestCase {
    private var workspace: URL!
    private var out: [String] = []
    private var errors: [String] = []
    private var written = Data()
    private var piped = Data()

    override func setUpWithError() throws {
        workspace = FileManager.default.temporaryDirectory.appendingPathComponent("PXEncCLITests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        out = []
        errors = []
        written = Data()
        piped = Data()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workspace)
    }

    private func runner(_ passwords: [String?], standardInput: [String?] = []) -> CommandRunner {
        CommandRunner(
            terminal: ScriptedPasswords(passwords),
            standardInput: ScriptedPasswords(standardInput),
            baseDeriver: FastDeriver(),
            currentDirectory: workspace,
            print: { [unowned self] in out.append($0) },
            printError: { [unowned self] in errors.append($0) },
            writeOutput: { [unowned self] in written.append($0) },
            pipedInput: { [unowned self] in
                // A file handle stands in for the pipe; the decryptor reads it front to back.
                let url = workspace.appendingPathComponent("stdin-\(UUID().uuidString)")
                try piped.write(to: url)
                return try FileHandle(forReadingFrom: url)
            }
        )
    }

    private func run(_ arguments: [String], passwords: [String?] = [], standardInput: [String?] = []) throws -> Int32 {
        runner(passwords, standardInput: standardInput).run(try ArgumentParser.parse(arguments))
    }

    func testEncryptVerifyInfoDecryptRoundTrip() throws {
        try Data("meet at nine".utf8).write(to: workspace.appendingPathComponent("note.txt"))
        try FileManager.default.createDirectory(at: workspace.appendingPathComponent("restored"), withIntermediateDirectories: true)

        XCTAssertEqual(try run(["encrypt", "note.txt"], passwords: ["pw", "pw"]), 0)
        XCTAssertEqual(try run(["verify", "note.txt.pxenc"], passwords: ["pw"]), 0)
        XCTAssertEqual(try run(["info", "note.txt.pxenc"]), 0)
        XCTAssertEqual(try run(["decrypt", "note.txt.pxenc", "-o", "restored"], passwords: ["pw"]), 0)

        let restored = workspace.appendingPathComponent("restored/note.txt")
        XCTAssertEqual(try String(contentsOf: restored, encoding: .utf8), "meet at nine")
        XCTAssertTrue(out.contains { $0.hasPrefix("note.txt.pxenc: OK (note.txt, ") }, "\(out)")
        XCTAssertTrue(errors.isEmpty, "\(errors)")
    }

    func testDecryptWithPasswordFromStandardInput() throws {
        try Data("meet at nine".utf8).write(to: workspace.appendingPathComponent("note.txt"))
        try FileManager.default.createDirectory(at: workspace.appendingPathComponent("restored"), withIntermediateDirectories: true)
        XCTAssertEqual(try run(["encrypt", "note.txt", "--password-stdin"], standardInput: ["pw"]), 0)

        XCTAssertEqual(try run(["decrypt", "note.txt.pxenc", "-o", "restored", "--password-stdin"], standardInput: ["pw"]), 0)

        let restored = workspace.appendingPathComponent("restored/note.txt")
        XCTAssertEqual(try String(contentsOf: restored, encoding: .utf8), "meet at nine")
        XCTAssertTrue(errors.isEmpty, "\(errors)")
    }

    func testInfoDescribesTheHeaderWithoutAPassword() throws {
        try Data("x".utf8).write(to: workspace.appendingPathComponent("a.txt"))
        try Keyfile.generateContents().write(to: workspace.appendingPathComponent("my.key"))
        XCTAssertEqual(try run(["encrypt", "a.txt", "-k", "my.key", "--level", "high", "--password-stdin"], standardInput: ["pw"]), 0)
        out = []

        XCTAssertEqual(try run(["info", "a.txt.pxenc"]), 0)

        XCTAssertEqual(out, ["a.txt.pxenc: format v3, high security (1500000 PBKDF2 iterations), needs a keyfile"])
    }

    func testInfoAsJSONForScripts() throws {
        try Data("x".utf8).write(to: workspace.appendingPathComponent("a.txt"))
        try Data("y".utf8).write(to: workspace.appendingPathComponent("b.txt"))
        try Keyfile.generateContents().write(to: workspace.appendingPathComponent("my.key"))
        XCTAssertEqual(try run(["encrypt", "a.txt", "-k", "my.key", "--level", "high", "--password-stdin"], standardInput: ["pw"]), 0)
        XCTAssertEqual(try run(["encrypt", "b.txt", "--hide-size", "--password-stdin"], standardInput: ["pw"]), 0)
        out = []

        XCTAssertEqual(try run(["info", "--json", "a.txt.pxenc", "b.txt.pxenc", "missing.pxenc"]), 1, "A missing file still fails the run")

        XCTAssertEqual(out.count, 1, "One array for the whole run")
        let parsed = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(out[0].utf8)) as? [[String: Any]])
        XCTAssertEqual(parsed.count, 2, "Failed files are reported on standard error only")
        XCTAssertEqual(parsed[0]["file"] as? String, "a.txt.pxenc")
        XCTAssertEqual(parsed[0]["format"] as? Int, 3)
        XCTAssertEqual(parsed[0]["securityLevel"] as? String, "high")
        XCTAssertEqual(parsed[0]["iterations"] as? Int, 1_500_000)
        XCTAssertEqual(parsed[0]["requiresKeyfile"] as? Bool, true)
        XCTAssertTrue(parsed[0]["padded"] is NSNull, "Unknown is an explicit null, not a missing key")
        XCTAssertEqual(parsed[1]["securityLevel"] as? String, "standard")
        XCTAssertEqual(parsed[1]["requiresKeyfile"] as? Bool, false)
        XCTAssertEqual(parsed[1]["padded"] as? Bool, true)
        XCTAssertEqual(errors.count, 1)
    }

    func testArmorAndUnarmorRoundTripInEveryStyle() throws {
        try Data("meet at nine".utf8).write(to: workspace.appendingPathComponent("note.txt"))
        XCTAssertEqual(try run(["encrypt", "note.txt", "--password-stdin"], standardInput: ["pw"]), 0)
        let encrypted = try Data(contentsOf: workspace.appendingPathComponent("note.txt.pxenc"))
        try FileManager.default.createDirectory(at: workspace.appendingPathComponent("back"), withIntermediateDirectories: true)

        for style in BlockStyle.allCases {
            out = []
            XCTAssertEqual(try run(["armor", "--style", style.rawValue, "note.txt.pxenc"]), 0)
            XCTAssertEqual(out.count, 1)
            XCTAssertEqual(BlockStyle.style(of: out[0]), style)

            piped = Data(out[0].utf8)
            out = []
            XCTAssertEqual(try run(["unarmor", "-", "-o", "back"]), 0, "\(style)")
            let saved = try XCTUnwrap(out.last?.components(separatedBy: " → ").last)
            XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: saved)), encrypted, "\(style): the same file again")
        }
        XCTAssertTrue(errors.isEmpty, "\(errors)")
    }

    func testArmorRefusesWhatIsNotASmallEncryptedFile() throws {
        try Data("plain".utf8).write(to: workspace.appendingPathComponent("plain.txt"))
        XCTAssertEqual(try run(["armor", "plain.txt"]), 1)
        XCTAssertEqual(errors.last, "pxenc: plain.txt: " + EncryptionError.notAnEncryptedFile.localizedDescription)

        try Data("no block here".utf8).write(to: workspace.appendingPathComponent("note.txt"))
        XCTAssertEqual(try run(["unarmor", "note.txt"]), 1)
        XCTAssertEqual(errors.last, "pxenc: note.txt: " + EncryptionError.noEncryptedText.localizedDescription)
    }

    func testArmorAndUnarmorAsJSON() throws {
        try Data("x".utf8).write(to: workspace.appendingPathComponent("a.txt"))
        XCTAssertEqual(try run(["encrypt", "a.txt", "--password-stdin"], standardInput: ["pw"]), 0)
        out = []

        XCTAssertEqual(try run(["armor", "--json", "--style", "words", "a.txt.pxenc"]), 0)
        var parsed = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(out[0].utf8)) as? [[String: Any]])
        XCTAssertEqual(parsed[0]["file"] as? String, "a.txt.pxenc")
        XCTAssertEqual(parsed[0]["style"] as? String, "words")
        let text = try XCTUnwrap(parsed[0]["text"] as? String)
        try Data(text.utf8).write(to: workspace.appendingPathComponent("block.txt"))

        out = []
        XCTAssertEqual(try run(["unarmor", "--json", "block.txt"]), 0)
        parsed = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(out[0].utf8)) as? [[String: Any]])
        XCTAssertEqual(parsed[0]["inputs"] as? [String], [workspace.appendingPathComponent("block.txt").path])
        XCTAssertEqual(parsed[0]["output"] as? String, workspace.appendingPathComponent("Text Block.pxenc").path)
    }

    func testVerifyAsJSONForScripts() throws {
        try Data("meet at nine".utf8).write(to: workspace.appendingPathComponent("note.txt"))
        XCTAssertEqual(try run(["encrypt", "note.txt", "--password-stdin"], standardInput: ["pw"]), 0)
        out = []

        XCTAssertEqual(try run(["verify", "--json", "note.txt.pxenc", "missing.pxenc", "--password-stdin"], standardInput: ["pw"]), 1)

        XCTAssertEqual(out.count, 1, "One array for the whole run")
        let parsed = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(out[0].utf8)) as? [[String: Any]])
        XCTAssertEqual(parsed.count, 1, "The missing file is reported on standard error only")
        XCTAssertEqual(parsed[0]["file"] as? String, "note.txt.pxenc")
        XCTAssertEqual(parsed[0]["originalName"] as? String, "note.txt")
        XCTAssertEqual(parsed[0]["byteCount"] as? Int, 12)
        XCTAssertEqual(errors.count, 1)
    }

    func testEncryptAndDecryptReportOutputPathsAsJSON() throws {
        try Data("x".utf8).write(to: workspace.appendingPathComponent("a.txt"))
        try Data("y".utf8).write(to: workspace.appendingPathComponent("b.txt"))
        func reports() throws -> [[String: Any]] {
            XCTAssertEqual(out.count, 1, "One array for the whole run: \(out)")
            return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(out[0].utf8)) as? [[String: Any]])
        }
        func path(_ name: String) -> String { workspace.appendingPathComponent(name).path }

        XCTAssertEqual(try run(["encrypt", "--json", "a.txt", "b.txt", "missing.txt", "--password-stdin"], standardInput: ["pw"]), 1)
        var parsed = try reports()
        XCTAssertEqual(parsed.count, 2, "The missing file is reported on standard error only")
        XCTAssertEqual(parsed[0]["inputs"] as? [String], [path("a.txt")])
        XCTAssertEqual(parsed[0]["output"] as? String, path("a.txt.pxenc"))
        XCTAssertEqual(parsed[1]["output"] as? String, path("b.txt.pxenc"))
        XCTAssertEqual(errors.count, 1)

        out = []
        try FileManager.default.createDirectory(at: workspace.appendingPathComponent("out"), withIntermediateDirectories: true)
        XCTAssertEqual(try run(["decrypt", "--json", "a.txt.pxenc", "-o", "out", "--password-stdin"], standardInput: ["pw"]), 0)
        parsed = try reports()
        XCTAssertEqual(parsed.count, 1)
        XCTAssertEqual(parsed[0]["inputs"] as? [String], [path("a.txt.pxenc")])
        XCTAssertEqual(parsed[0]["output"] as? String, path("out/a.txt"))

        out = []
        XCTAssertEqual(try run(["encrypt", "--json", "a.txt", "b.txt", "--archive", "Both", "--password-stdin"], standardInput: ["pw"]), 0)
        parsed = try reports()
        XCTAssertEqual(parsed[0]["inputs"] as? [String], [path("a.txt"), path("b.txt")], "An archive lists every root")
        XCTAssertEqual(parsed[0]["output"] as? String, path("Both.pxbundle.pxenc"))

        out = []
        piped = Data("from a pipe".utf8)
        XCTAssertEqual(try run(["encrypt", "--json", "-", "--name", "log.txt"], passwords: ["pw", "pw"]), 0)
        parsed = try reports()
        XCTAssertEqual(parsed[0]["inputs"] as? [String], ["-"], "Piped data has no path")
        XCTAssertEqual(parsed[0]["output"] as? String, path("log.txt.pxenc"))

        out = []
        XCTAssertEqual(try run(["encrypt", "--json", "missing.txt", "--password-stdin"], standardInput: ["pw"]), 1)
        XCTAssertTrue(try reports().isEmpty, "Still one (empty) array, so a script's parser always gets a document")
    }

    func testOneBadFileFailsTheRunButNotTheOthers() throws {
        try Data("x".utf8).write(to: workspace.appendingPathComponent("a.txt"))
        try Data("y".utf8).write(to: workspace.appendingPathComponent("b.txt"))
        XCTAssertEqual(try run(["encrypt", "a.txt", "missing.txt", "b.txt", "--password-stdin"], standardInput: ["pw"]), 1)

        XCTAssertEqual(out.count, 2)
        XCTAssertEqual(errors.count, 1)
        XCTAssertTrue(errors[0].hasPrefix("pxenc: missing.txt: "))
        XCTAssertTrue(FileManager.default.fileExists(atPath: workspace.appendingPathComponent("b.txt.pxenc").path))
    }

    func testWrongPasswordAndMismatchedConfirmation() throws {
        try Data("x".utf8).write(to: workspace.appendingPathComponent("a.txt"))
        XCTAssertEqual(try run(["encrypt", "a.txt"], passwords: ["one", "two"]), 1)
        XCTAssertEqual(errors.last, "pxenc: The passwords do not match.")

        XCTAssertEqual(try run(["encrypt", "a.txt"], passwords: ["pw", "pw"]), 0)
        XCTAssertEqual(try run(["verify", "a.txt.pxenc"], passwords: ["wrong"]), 1)
        XCTAssertEqual(errors.last, "pxenc: a.txt.pxenc: " + EncryptionError.wrongPassword.localizedDescription)
    }

    func testRelativePathsResolveInsideTheWorkingFolder() throws {
        // `workspace` has no trailing slash, as a URL built with appendingPathComponent often does.
        XCTAssertFalse(workspace.hasDirectoryPath)
        try Data("x".utf8).write(to: workspace.appendingPathComponent("here.txt"))
        XCTAssertEqual(try run(["encrypt", "here.txt", "--password-stdin"], standardInput: ["pw"]), 0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: workspace.appendingPathComponent("here.txt.pxenc").path))
    }

    func testFoldersGoIntoOneArchiveThatDecryptsToAFolder() throws {
        let trip = workspace.appendingPathComponent("Trip/Day 1", isDirectory: true)
        try FileManager.default.createDirectory(at: trip, withIntermediateDirectories: true)
        try Data("sea".utf8).write(to: trip.appendingPathComponent("beach.txt"))
        try Data("map".utf8).write(to: workspace.appendingPathComponent("Trip/route.txt"))
        try Data("hidden".utf8).write(to: workspace.appendingPathComponent("Trip/.DS_Store"))

        XCTAssertEqual(try run(["encrypt", "Trip"], passwords: ["pw", "pw"]), 1)
        XCTAssertEqual(errors.last, "pxenc: Trip: This is a folder. Use --archive <name> to encrypt it into one file.")

        XCTAssertEqual(try run(["encrypt", "Trip", "--archive", "Holiday", "--password-stdin"], standardInput: ["pw"]), 0)
        XCTAssertEqual(out.last?.hasPrefix("2 files → "), true, "\(out)")
        let archive = workspace.appendingPathComponent("Holiday.pxbundle.pxenc")
        XCTAssertTrue(FileManager.default.fileExists(atPath: archive.path))

        try FileManager.default.createDirectory(at: workspace.appendingPathComponent("out"), withIntermediateDirectories: true)
        XCTAssertEqual(try run(["decrypt", archive.path, "-o", "out", "--password-stdin"], standardInput: ["pw"]), 0)
        let restored = try FileManager.default.contentsOfDirectory(atPath: workspace.appendingPathComponent("out/Holiday").path)
        XCTAssertEqual(Set(restored), ["Day 1", "route.txt"], "Inner folders are kept")
        let beach = workspace.appendingPathComponent("out/Holiday/Day 1/beach.txt")
        XCTAssertEqual(try String(contentsOf: beach, encoding: .utf8), "sea")
    }

    func testProgressIsDrawnOnOneLineAndCleared() throws {
        var drawn: [String] = []
        let display = ProgressDisplay { drawn.append($0) }
        display.update(label: "film.mov", fraction: 0.001)
        display.update(label: "film.mov", fraction: 0.004)  // same whole percent: not redrawn
        display.update(label: "film.mov", fraction: 0.425)
        display.update(label: "film.mov", fraction: 1.2)
        display.finish()
        display.finish()

        XCTAssertEqual(drawn, [
            "\rfilm.mov  0%\u{1B}[K",
            "\rfilm.mov  42%\u{1B}[K",
            "\rfilm.mov  100%\u{1B}[K",
            "\r\u{1B}[K"
        ])
    }

    func testRunsReportProgressWhenADisplayIsGiven() throws {
        try Data(count: 300_000).write(to: workspace.appendingPathComponent("big.bin"))
        var drawn: [String] = []
        let runner = CommandRunner(
            terminal: ScriptedPasswords([]),
            standardInput: ScriptedPasswords(["pw"]),
            baseDeriver: FastDeriver(),
            currentDirectory: workspace,
            print: { _ in },
            printError: { _ in },
            progress: ProgressDisplay { drawn.append($0) }
        )
        XCTAssertEqual(runner.run(try ArgumentParser.parse(["encrypt", "big.bin", "--password-stdin"])), 0)
        XCTAssertEqual(drawn.last, "\r\u{1B}[K", "Cleared before the result line")
        XCTAssertTrue(drawn.contains("\rbig.bin  100%\u{1B}[K"))
    }

    func testListAndRestoreOnlyPartOfAnArchive() throws {
        let day = workspace.appendingPathComponent("Trip/Day 1", isDirectory: true)
        try FileManager.default.createDirectory(at: day, withIntermediateDirectories: true)
        try Data("sea".utf8).write(to: day.appendingPathComponent("beach.txt"))
        try Data("map".utf8).write(to: workspace.appendingPathComponent("Trip/route.txt"))
        XCTAssertEqual(try run(["encrypt", "Trip", "--archive", "Trip", "--password-stdin"], standardInput: ["pw"]), 0)
        out = []

        XCTAssertEqual(try run(["list", "Trip.pxbundle.pxenc", "--password-stdin"], standardInput: ["pw"]), 0)
        XCTAssertEqual(out.count, 2, "\(out)")
        XCTAssertTrue(out[0].hasSuffix("  Day 1/beach.txt") && out[1].hasSuffix("  route.txt"), "\(out)")
        XCTAssertEqual(out[0].count, out[1].count - "route.txt".count + "Day 1/beach.txt".count, "Sizes are aligned")

        try FileManager.default.createDirectory(at: workspace.appendingPathComponent("out"), withIntermediateDirectories: true)
        XCTAssertEqual(try run(["decrypt", "Trip.pxbundle.pxenc", "--only", "route.txt", "-o", "out", "--password-stdin"], standardInput: ["pw"]), 0)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: workspace.appendingPathComponent("out/Trip").path), ["route.txt"])

        XCTAssertEqual(try run(["decrypt", "Trip.pxbundle.pxenc", "--only", "nope", "-o", "out", "--password-stdin"], standardInput: ["pw"]), 1)
        XCTAssertEqual(errors.last, "pxenc: Trip.pxbundle.pxenc: " + EncryptionError.noMatchingEntries.localizedDescription)
    }

    func testListAsJSONForScripts() throws {
        let day = workspace.appendingPathComponent("Trip/Day 1", isDirectory: true)
        try FileManager.default.createDirectory(at: day, withIntermediateDirectories: true)
        try Data("sea".utf8).write(to: day.appendingPathComponent("beach.txt"))
        try Data("map!".utf8).write(to: workspace.appendingPathComponent("Trip/route.txt"))
        XCTAssertEqual(try run(["encrypt", "Trip", "--archive", "Trip", "--password-stdin"], standardInput: ["pw"]), 0)
        out = []

        XCTAssertEqual(try run(["list", "--json", "Trip.pxbundle.pxenc", "--password-stdin"], standardInput: ["pw"]), 0)

        XCTAssertEqual(out.count, 1, "Only the array, no per-file headings")
        XCTAssertTrue(out[0].contains("\"Day 1/beach.txt\""), "Slashes are not escaped: \(out[0])")
        let parsed = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(out[0].utf8)) as? [[String: Any]])
        XCTAssertEqual(parsed.first?["file"] as? String, "Trip.pxbundle.pxenc")
        let entries = try XCTUnwrap(parsed.first?["entries"] as? [[String: Any]])
        XCTAssertEqual(entries.compactMap { $0["path"] as? String }, ["Day 1/beach.txt", "route.txt"])
        XCTAssertEqual(entries.compactMap { $0["byteCount"] as? Int }, [3, 4])
    }

    func testOnlyIsRepeatableAndTrimsSlashes() throws {
        let invocation = try ArgumentParser.parse(["decrypt", "a.pxenc", "--only", "Day 1/", "--only=route.txt"])
        guard case .decrypt(_, let settings) = invocation else { return XCTFail("\(invocation)") }
        XCTAssertEqual(settings.selection, ["Day 1", "route.txt"])
        XCTAssertThrowsError(try ArgumentParser.parse(["encrypt", "a", "--only", "x"]))
    }

    func testStdoutStreamsAFileOrOneArchiveEntryAndNothingElse() throws {
        try Data("meet at nine".utf8).write(to: workspace.appendingPathComponent("note.txt"))
        XCTAssertEqual(try run(["encrypt", "note.txt", "--password-stdin"], standardInput: ["pw"]), 0)
        out = []

        XCTAssertEqual(try run(["decrypt", "note.txt.pxenc", "--stdout", "--password-stdin"], standardInput: ["pw"]), 0)
        XCTAssertEqual(String(decoding: written, as: UTF8.self), "meet at nine")
        XCTAssertEqual(out, [], "No result line mixed into the piped bytes")

        let day = workspace.appendingPathComponent("Trip/Day 1", isDirectory: true)
        try FileManager.default.createDirectory(at: day, withIntermediateDirectories: true)
        try Data("sea".utf8).write(to: day.appendingPathComponent("beach.txt"))
        try Data("map".utf8).write(to: workspace.appendingPathComponent("Trip/route.txt"))
        XCTAssertEqual(try run(["encrypt", "Trip", "--archive", "Trip", "--password-stdin"], standardInput: ["pw"]), 0)
        written = Data()

        XCTAssertEqual(try run(["decrypt", "Trip.pxbundle.pxenc", "--stdout", "--only", "Day 1/beach.txt", "--password-stdin"], standardInput: ["pw"]), 0)
        XCTAssertEqual(String(decoding: written, as: UTF8.self), "sea")

        XCTAssertEqual(try run(["decrypt", "Trip.pxbundle.pxenc", "--stdout", "--password-stdin"], standardInput: ["pw"]), 1)
        XCTAssertEqual(errors.last, "pxenc: Trip.pxbundle.pxenc: " + EncryptionError.archiveEntryRequired.localizedDescription)
    }

    func testEncryptsWhatIsPipedInUnderTheGivenName() throws {
        piped = Data("from a pipe".utf8)

        XCTAssertEqual(try run(["encrypt", "-", "--name", "log.txt"], passwords: ["pw", "pw"]), 0)
        XCTAssertEqual(out.last, "standard input → " + workspace.appendingPathComponent("log.txt.pxenc").path)

        XCTAssertEqual(try run(["decrypt", "log.txt.pxenc", "--stdout"], passwords: ["pw"]), 0)
        XCTAssertEqual(String(decoding: written, as: UTF8.self), "from a pipe")
        XCTAssertTrue(errors.isEmpty, "\(errors)")
    }

    func testDecryptsWhatIsPipedIn() throws {
        try Data("meet at nine".utf8).write(to: workspace.appendingPathComponent("note.txt"))
        XCTAssertEqual(try run(["encrypt", "note.txt", "--password-stdin"], standardInput: ["pw"]), 0)
        piped = try Data(contentsOf: workspace.appendingPathComponent("note.txt.pxenc"))
        try FileManager.default.createDirectory(at: workspace.appendingPathComponent("out"), withIntermediateDirectories: true)

        XCTAssertEqual(try run(["decrypt", "-", "-o", "out"], passwords: ["pw"]), 0)
        XCTAssertEqual(try String(contentsOf: workspace.appendingPathComponent("out/note.txt"), encoding: .utf8), "meet at nine")
        XCTAssertEqual(out.last, "standard input → " + workspace.appendingPathComponent("out/note.txt").path)

        XCTAssertEqual(try run(["decrypt", "-", "--stdout"], passwords: ["pw"]), 0)
        XCTAssertEqual(String(decoding: written, as: UTF8.self), "meet at nine")

        piped = piped.dropLast(5)
        XCTAssertEqual(try run(["decrypt", "-", "--stdout"], passwords: ["pw"]), 1, "A cut-off pipe fails")
        XCTAssertEqual(errors.last, "pxenc: -: " + EncryptionError.corruptedFile.localizedDescription)
    }

    func testVerifyAndListReadFromAPipeToo() throws {
        let day = workspace.appendingPathComponent("Trip/Day 1", isDirectory: true)
        try FileManager.default.createDirectory(at: day, withIntermediateDirectories: true)
        try Data("sea".utf8).write(to: day.appendingPathComponent("beach.txt"))
        XCTAssertEqual(try run(["encrypt", "Trip", "--archive", "Trip", "--password-stdin"], standardInput: ["pw"]), 0)
        piped = try Data(contentsOf: workspace.appendingPathComponent("Trip.pxbundle.pxenc"))
        out = []

        XCTAssertEqual(try run(["verify", "-"], passwords: ["pw"]), 0)
        XCTAssertTrue(out.last?.hasPrefix("standard input: OK (Trip.pxbundle, ") == true, "\(out)")
        XCTAssertEqual(try run(["list", "-"], passwords: ["pw"]), 0)
        XCTAssertTrue(out.last?.hasSuffix("beach.txt") == true, "\(out)")
        XCTAssertThrowsError(try run(["list", "-", "--password-stdin"], standardInput: ["pw"]), "Rejected before running")

        XCTAssertEqual(try run(["info", "-"]), 0, "No password needed")
        XCTAssertTrue(out.last?.hasPrefix("standard input: format v") == true, "\(out)")
        piped = Data("not encrypted".utf8)
        XCTAssertEqual(try run(["info", "-"]), 1)
        XCTAssertEqual(errors.last, "pxenc: -: " + EncryptionError.notAnEncryptedFile.localizedDescription)
    }

    func testPipedDataCannotPretendToBeAnArchive() throws {
        XCTAssertEqual(try run(["encrypt", "-", "--name", "x.pxbundle"], passwords: ["pw", "pw"]), 1)
        XCTAssertEqual(errors.last, "pxenc: x.pxbundle: " + EncryptionError.invalidFileName.localizedDescription)
    }

    func testNoTerminalPointsToPasswordStdin() throws {
        XCTAssertEqual(try run(["verify", "a.pxenc"], passwords: [nil]), 1)
        XCTAssertEqual(errors, ["pxenc: No terminal to ask for the password. Use --password-stdin in scripts."])
    }
}

/// Answers prompts in order; `nil` behaves like "no terminal" or end of input.
private final class ScriptedPasswords: PasswordReading {
    private var answers: [String?]

    init(_ answers: [String?]) {
        self.answers = answers
    }

    func readPassword(prompt: String) -> String? {
        answers.isEmpty ? nil : answers.removeFirst()
    }
}

/// Skips PBKDF2's deliberate slowness; the format and keyfile logic stay real.
private struct FastDeriver: KeyDeriving {
    func deriveKey(from password: String, parameters: KeyDerivationParameters) throws -> SymmetricKey {
        SymmetricKey(data: SHA256.hash(data: Data(password.utf8) + parameters.salt))
    }
}
