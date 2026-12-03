import EncryptionCore
import XCTest
@testable import ProEncrypterApp

@MainActor
final class ChangePasswordModelTests: XCTestCase {
    private var changer: FakePasswordChanger!
    private var preferences: PreferencesModel!
    private var model: ChangePasswordModel!

    private let encrypted = FileItem(url: URL(fileURLWithPath: "/tmp/secret.pxenc"), operation: .decrypt, byteCount: 10)

    override func setUp() async throws {
        changer = FakePasswordChanger()
        preferences = PreferencesModel(store: PreferencesStore(defaults: .ephemeral()))
        model = ChangePasswordModel(changer: changer, preferencesModel: preferences)
    }

    func testOnlyEncryptedFilesCanBeChanged() {
        model.begin(FileItem(url: URL(fileURLWithPath: "/tmp/a.jpg"), operation: .encrypt, byteCount: 1))
        XCTAssertNil(model.target)
        model.begin(encrypted)
        XCTAssertEqual(model.target?.url, encrypted.url)
    }

    func testSubmitRequiresCurrentAndMatchingNewPassword() {
        model.begin(encrypted)
        model.newPassword = "new-pass"
        model.confirmation = "new-pass"
        XCTAssertFalse(model.canSubmit, "Current password missing")

        model.currentPassword = "old-pass"
        XCTAssertTrue(model.canSubmit)

        model.confirmation = "typo"
        XCTAssertTrue(model.showsMismatchWarning)
        XCTAssertFalse(model.canSubmit)

        model.newPassword = "old-pass"
        model.confirmation = "old-pass"
        XCTAssertFalse(model.canSubmit, "The new password must differ")
    }

    func testSavedPasswordReplacesTheCurrentOne() {
        var saved = encrypted
        saved.hasRememberedPassword = true
        model.begin(saved)
        XCTAssertFalse(model.needsCurrentPassword)
        model.generatePassword()
        XCTAssertTrue(model.canSubmit)
    }

    func testSuccessfulChangeReportsAndCloses() async {
        preferences.preferences.securityLevel = .high
        preferences.preferences.remembersPasswords = true
        var changed: [URL] = []
        model.onPasswordChanged = { changed.append($0) }
        model.begin(encrypted)
        model.currentPassword = "old"
        model.generatePassword()
        let new = model.newPassword

        await model.submit()?.value

        XCTAssertEqual(changed, [encrypted.url])
        XCTAssertNil(model.target)
        XCTAssertFalse(model.isWorking)
        XCTAssertEqual(model.newPassword, "", "Passwords are cleared")
        let request = try? XCTUnwrap(changer.requests.first)
        XCTAssertEqual(request?.old, "old")
        XCTAssertEqual(request?.new, new)
        XCTAssertEqual(request?.level, .high)
        XCTAssertEqual(request?.remember, true)
    }

    func testFailureKeepsTheSheetOpenWithAnError() async {
        changer.error = EncryptionError.wrongPassword
        model.begin(encrypted)
        model.currentPassword = "bad"
        model.generatePassword()

        await model.submit()?.value

        XCTAssertNotNil(model.target)
        XCTAssertEqual(model.errorMessage, EncryptionError.wrongPassword.localizedDescription)
        XCTAssertFalse(model.isWorking)
    }
}

/// The real service against real files, with an in-memory vault instead of the Keychain.
final class PasswordChangeServiceTests: XCTestCase {
    private var workspace: URL!

    override func setUpWithError() throws {
        workspace = FileManager.default.temporaryDirectory
            .appendingPathComponent("PasswordChangeServiceTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workspace)
    }

    func testSavedPasswordFollowsTheFileToItsNewIdentity() async throws {
        let configuration = CryptoConfiguration(chunkSize: 64, iterations: 1_000)
        let vault = InMemoryPasswordVault()
        let passwords = RememberedPasswords(vault: vault)
        let service = PasswordChangeService(
            makeChanger: { _ in PasswordChanger(encryptor: FileEncryptor(configuration: configuration)) },
            passwords: passwords
        )
        let source = workspace.appendingPathComponent("note.txt")
        try Data("hello".utf8).write(to: source)
        let encrypted = try FileEncryptor(configuration: configuration).encrypt(fileAt: source, into: workspace, password: "old")
        try passwords.remember("old", forEncryptedFileAt: encrypted)
        let oldIdentifier = try XCTUnwrap(EncryptedFileInspector.fileIdentifier(at: encrypted))

        // Empty "current password": the saved one is used.
        try await service.changePassword(of: encrypted, from: "", to: "new", securityLevel: .standard, remembersPassword: false)

        XCTAssertFalse(vault.containsPassword(for: oldIdentifier), "The stale entry is removed")
        XCTAssertEqual(passwords.candidates(typed: "", forEncryptedFileAt: encrypted), ["new"])
        XCTAssertEqual(try FileDecryptor().decryptInMemory(fileAt: encrypted, password: "new").data, Data("hello".utf8))
    }
}

final class FakePasswordChanger: PasswordChanging, @unchecked Sendable {
    struct Request { let url: URL; let old: String; let new: String; let level: SecurityLevel; let remember: Bool }

    private let lock = NSLock()
    private var _requests: [Request] = []
    private var _error: Error?

    var requests: [Request] { lock.lock(); defer { lock.unlock() }; return _requests }
    var error: Error? {
        get { lock.lock(); defer { lock.unlock() }; return _error }
        set { lock.lock(); defer { lock.unlock() }; _error = newValue }
    }

    func changePassword(
        of url: URL,
        from oldPassword: String,
        to newPassword: String,
        securityLevel: SecurityLevel,
        remembersPassword: Bool
    ) async throws {
        let error: Error? = {
            lock.lock(); defer { lock.unlock() }
            _requests.append(Request(url: url, old: oldPassword, new: newPassword, level: securityLevel, remember: remembersPassword))
            return _error
        }()
        if let error { throw error }
    }
}
