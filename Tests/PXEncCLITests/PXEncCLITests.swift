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

    func testUsageErrors() {
        let cases: [([String], String)] = [
            (["shred", "a"], "Unknown command 'shred'."),
            (["encrypt"], "No files given."),
            (["encrypt", "a", "--colour"], "Unknown option '--colour'."),
            (["decrypt", "a.pxenc", "--level", "high"], "--level cannot be used with decrypt."),
            (["info", "a.pxenc", "-k", "x"], "-k cannot be used with info."),
            (["encrypt", "a", "--output"], "--output needs a value."),
            (["encrypt", "a", "--hide-name=yes"], "--hide-name does not take a value."),
            (["encrypt", "a", "--level", "extreme"], "Unknown level 'extreme'. Use standard, high or maximum.")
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

    override func setUpWithError() throws {
        workspace = FileManager.default.temporaryDirectory.appendingPathComponent("PXEncCLITests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
        out = []
        errors = []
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
            printError: { [unowned self] in errors.append($0) }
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
