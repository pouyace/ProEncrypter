import CryptoKit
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
        XCTAssertFalse(model.isPresented)
        model.begin(encrypted)
        XCTAssertEqual(model.targets.map(\.url), [encrypted.url])
        XCTAssertEqual(model.subject, "secret.pxenc")
    }

    func testTitlesFollowWhatTheSheetWillDo() {
        model.begin(encrypted)
        XCTAssertEqual(model.title, "Change Password")
        XCTAssertEqual(model.submitTitle, "Change Password")

        model.keepsPassword = true
        XCTAssertEqual(model.title, "Upgrade Security")
        XCTAssertEqual(model.submitTitle, "Upgrade")

        model.keyfileChange = .remove
        XCTAssertEqual(model.title, "Change Keyfile")
        XCTAssertEqual(model.submitTitle, "Change Keyfile")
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
        XCTAssertFalse(model.isPresented)
        XCTAssertFalse(model.isWorking)
        XCTAssertEqual(model.newPassword, "", "Passwords are cleared")
        let request = try? XCTUnwrap(changer.requests.first)
        XCTAssertEqual(request?.old, "old")
        XCTAssertEqual(request?.new, new)
        XCTAssertEqual(request?.level, .high)
        XCTAssertEqual(request?.remember, true)
    }

    func testUpgradeKeepsThePasswordAndNeedsNoNewOne() async {
        preferences.preferences.securityLevel = .maximum
        model.begin(encrypted, keepingPassword: true)
        XCTAssertTrue(model.keepsPassword)
        XCTAssertFalse(model.canSubmit, "Still needs the current password")

        model.currentPassword = "old"
        XCTAssertTrue(model.canSubmit, "No new password required")
        XCTAssertEqual(model.targetLevel, .maximum)

        await model.submit()?.value

        let request = changer.requests.first
        XCTAssertEqual(request?.old, "old")
        XCTAssertNil(request?.new ?? nil, "nil means keep the current password")
        XCTAssertEqual(request?.level, .maximum)
        XCTAssertFalse(model.keepsPassword, "Reset for the next use")
    }

    func testFailureKeepsTheSheetOpenWithAnError() async {
        changer.error = EncryptionError.wrongPassword
        model.begin(encrypted)
        model.currentPassword = "bad"
        model.generatePassword()

        await model.submit()?.value

        XCTAssertTrue(model.isPresented)
        XCTAssertEqual(model.errorMessage, EncryptionError.wrongPassword.localizedDescription)
        XCTAssertFalse(model.isWorking)
    }

    // MARK: - Several files

    private let second = FileItem(url: URL(fileURLWithPath: "/tmp/second.pxenc"), operation: .decrypt, byteCount: 10)
    private let third = FileItem(url: URL(fileURLWithPath: "/tmp/third.pxenc"), operation: .decrypt, byteCount: 10)

    func testGroupGetsTheSameNewPasswordAndClosesWhenAllSucceed() async {
        var changed: [URL] = []
        model.onPasswordChanged = { changed.append($0) }
        model.begin([encrypted, FileItem(url: URL(fileURLWithPath: "/tmp/a.jpg"), operation: .encrypt, byteCount: 1), second])
        XCTAssertEqual(model.targets.map(\.url), [encrypted.url, second.url], "Unencrypted files are left out")
        XCTAssertEqual(model.subject, "2 files")
        model.currentPassword = "old"
        model.generatePassword()
        let new = model.newPassword

        await model.submit()?.value

        XCTAssertEqual(changer.requests.map(\.url), [encrypted.url, second.url])
        XCTAssertTrue(changer.requests.allSatisfy { $0.old == "old" && $0.new == new })
        XCTAssertEqual(changed, [encrypted.url, second.url])
        XCTAssertFalse(model.isPresented)
    }

    func testGroupFailureKeepsOnlyTheFailedFiles() async {
        changer.failures = [second.url: EncryptionError.wrongPassword]
        var changed: [URL] = []
        model.onPasswordChanged = { changed.append($0) }
        model.begin([encrypted, second, third])
        model.currentPassword = "old"
        model.generatePassword()

        await model.submit()?.value

        XCTAssertEqual(changer.requests.count, 3, "One failure does not stop the others")
        XCTAssertEqual(changed, [encrypted.url, third.url])
        XCTAssertEqual(model.targets.map(\.url), [second.url])
        XCTAssertEqual(
            model.errorMessage,
            "1 of 3 files were not changed. second.pxenc: " + EncryptionError.wrongPassword.localizedDescription
        )
    }

    func testKeyfileFilesNeedTheKeyfileWhichIsPassedOn() async {
        var locked = encrypted
        locked.requiresKeyfile = true
        model.begin([locked, second])
        model.currentPassword = "old"
        model.generatePassword()
        XCTAssertTrue(model.isMissingKeyfile)
        XCTAssertFalse(model.canSubmit)

        let keyfile = Keyfile(digest: Data(repeating: 3, count: 32))
        model.begin([locked, second], keyfile: keyfile)
        model.currentPassword = "old"
        model.generatePassword()
        XCTAssertFalse(model.isMissingKeyfile)
        XCTAssertTrue(model.canSubmit)

        await model.submit()?.value

        XCTAssertEqual(changer.requests.map(\.keyfile), [keyfile, keyfile])
        XCTAssertFalse(model.isMissingKeyfile, "Dismissing forgets the keyfile")
    }

    func testKeyfileChoicesDependOnTheFilesAndTheChosenKeyfile() async {
        var locked = second
        locked.requiresKeyfile = true
        model.begin([encrypted])
        XCTAssertEqual(model.availableKeyfileChanges, [.keep], "Nothing to add without a keyfile, nothing to remove")

        let keyfile = Keyfile(digest: Data(repeating: 4, count: 32))
        model.begin([encrypted, locked], keyfile: keyfile)
        XCTAssertEqual(model.availableKeyfileChanges, [.keep, .add, .remove])

        model.keyfileChange = .add
        model.keepsPassword = true
        model.currentPassword = "old"
        XCTAssertTrue(model.canSubmit, "Only the keyfile changes")

        await model.submit()?.value

        XCTAssertEqual(changer.requests.map(\.change.keyfileChange), [.add, .add])
        XCTAssertTrue(changer.requests.allSatisfy { $0.new == nil && $0.keyfile == keyfile })
        model.begin([encrypted], keyfile: keyfile)
        XCTAssertEqual(model.keyfileChange, .keep, "Reset for the next use")
    }

    func testCurrentPasswordIsOptionalOnlyWhenEveryFileHasASavedOne() {
        var saved = encrypted
        saved.hasRememberedPassword = true
        model.begin([saved, second])
        XCTAssertTrue(model.needsCurrentPassword)
        var savedToo = second
        savedToo.hasRememberedPassword = true
        model.begin([saved, savedToo])
        XCTAssertFalse(model.needsCurrentPassword)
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

    func testUpgradeReEncryptsAtTheNewLevelWithTheSamePassword() async throws {
        let fast = FastTestKeyDeriver()
        let passwords = RememberedPasswords(vault: InMemoryPasswordVault())
        let service = PasswordChangeService(baseDeriver: fast, passwords: passwords)
        let source = workspace.appendingPathComponent("old.txt")
        try Data("legacy".utf8).write(to: source)
        let encrypted = try FileEncryptor(configuration: SecurityLevel.standard.configuration, keyDeriver: fast)
            .encrypt(fileAt: source, into: workspace, password: "same")
        XCTAssertEqual(EncryptedFileInspector.securityLevel(at: encrypted), .standard)

        try await service.changePassword(of: encrypted, PasswordChange(oldPassword: "same", newPassword: nil, securityLevel: .high, remembersPassword: true, keyfile: nil), progress: nil)

        XCTAssertEqual(EncryptedFileInspector.securityLevel(at: encrypted), .high)
        XCTAssertEqual(try FileDecryptor(keyDeriver: fast).decryptInMemory(fileAt: encrypted, password: "same").data, Data("legacy".utf8))
        XCTAssertEqual(passwords.candidates(typed: "", forEncryptedFileAt: encrypted), ["same"], "The kept password is saved")
    }

    func testSavedPasswordFollowsTheFileToItsNewIdentity() async throws {
        let configuration = CryptoConfiguration(chunkSize: 64, iterations: 1_000)
        let vault = InMemoryPasswordVault()
        let passwords = RememberedPasswords(vault: vault)
        let service = PasswordChangeService(
            makeChanger: { _, opening, locking in
                PasswordChanger(
                    encryptor: FileEncryptor(configuration: configuration, keyDeriver: locking),
                    decryptor: FileDecryptor(keyDeriver: opening)
                )
            },
            passwords: passwords
        )
        let source = workspace.appendingPathComponent("note.txt")
        try Data("hello".utf8).write(to: source)
        let encrypted = try FileEncryptor(configuration: configuration).encrypt(fileAt: source, into: workspace, password: "old")
        try passwords.remember("old", forEncryptedFileAt: encrypted)
        let oldIdentifier = try XCTUnwrap(EncryptedFileInspector.fileIdentifier(at: encrypted))

        // Empty "current password": the saved one is used.
        try await service.changePassword(of: encrypted, PasswordChange(oldPassword: "", newPassword: "new", securityLevel: .standard, remembersPassword: false, keyfile: nil), progress: nil)

        XCTAssertFalse(vault.containsPassword(for: oldIdentifier), "The stale entry is removed")
        XCTAssertEqual(passwords.candidates(typed: "", forEncryptedFileAt: encrypted), ["new"])
        XCTAssertEqual(try FileDecryptor().decryptInMemory(fileAt: encrypted, password: "new").data, Data("hello".utf8))
    }

    func testKeyfileFileStaysBehindItsKeyfile() async throws {
        let fast = FastTestKeyDeriver()
        let service = PasswordChangeService(baseDeriver: fast, passwords: RememberedPasswords(vault: InMemoryPasswordVault()))
        let keyfile = Keyfile(digest: Data(repeating: 7, count: 32))
        let source = workspace.appendingPathComponent("locked.txt")
        try Data("two factors".utf8).write(to: source)
        let encrypted = try FileEncryptor(
            configuration: SecurityLevel.standard.configuration,
            keyDeriver: KeyfileKeyDeriver(keyfile: keyfile, base: fast)
        ).encrypt(fileAt: source, into: workspace, password: "old")

        do {
            try await service.changePassword(of: encrypted, PasswordChange(oldPassword: "old", newPassword: "new", securityLevel: .standard, remembersPassword: false, keyfile: nil), progress: nil)
            XCTFail("A keyfile file cannot change without its keyfile")
        } catch {
            XCTAssertEqual(error as? EncryptionError, .keyfileRequired)
        }

        try await service.changePassword(of: encrypted, PasswordChange(oldPassword: "old", newPassword: "new", securityLevel: .high, remembersPassword: false, keyfile: keyfile), progress: nil)

        XCTAssertTrue(EncryptedFileInspector.requiresKeyfile(at: encrypted), "Still needs the keyfile")
        XCTAssertEqual(EncryptedFileInspector.securityLevel(at: encrypted), .high)
        let opened = try FileDecryptor(keyDeriver: KeyfileKeyDeriver(keyfile: keyfile, base: fast))
            .decryptInMemory(fileAt: encrypted, password: "new")
        XCTAssertEqual(opened.data, Data("two factors".utf8))
    }

    func testKeyfileCanBeAddedAndRemovedKeepingThePassword() async throws {
        let fast = FastTestKeyDeriver()
        let service = PasswordChangeService(baseDeriver: fast, passwords: RememberedPasswords(vault: InMemoryPasswordVault()))
        let keyfile = Keyfile(digest: Data(repeating: 5, count: 32))
        let source = workspace.appendingPathComponent("plain.txt")
        try Data("x".utf8).write(to: source)
        let encrypted = try FileEncryptor(configuration: SecurityLevel.standard.configuration, keyDeriver: fast)
            .encrypt(fileAt: source, into: workspace, password: "pw")
        var change = PasswordChange(oldPassword: "pw", newPassword: nil, securityLevel: .standard, remembersPassword: false, keyfile: keyfile)

        try await service.changePassword(of: encrypted, change, progress: nil)
        XCTAssertFalse(EncryptedFileInspector.requiresKeyfile(at: encrypted), "Selecting a keyfile alone never adds it")

        change.keyfileChange = .add
        try await service.changePassword(of: encrypted, change, progress: nil)
        XCTAssertTrue(EncryptedFileInspector.requiresKeyfile(at: encrypted))
        XCTAssertNoThrow(try FileDecryptor(keyDeriver: KeyfileKeyDeriver(keyfile: keyfile, base: fast)).decryptInMemory(fileAt: encrypted, password: "pw"))

        change.keyfileChange = .remove
        try await service.changePassword(of: encrypted, change, progress: nil)
        XCTAssertFalse(EncryptedFileInspector.requiresKeyfile(at: encrypted))
        XCTAssertNoThrow(try FileDecryptor(keyDeriver: fast).decryptInMemory(fileAt: encrypted, password: "pw"))
    }
}

final class FakePasswordChanger: PasswordChanging, @unchecked Sendable {
    struct Request {
        let url: URL
        let change: PasswordChange
        var old: String { change.oldPassword }
        var new: String? { change.newPassword }
        var level: SecurityLevel { change.securityLevel }
        var remember: Bool { change.remembersPassword }
        var keyfile: Keyfile? { change.keyfile }
    }

    private let lock = NSLock()
    private var _requests: [Request] = []
    private var _error: Error?

    var requests: [Request] { lock.lock(); defer { lock.unlock() }; return _requests }
    var error: Error? {
        get { lock.lock(); defer { lock.unlock() }; return _error }
        set { lock.lock(); defer { lock.unlock() }; _error = newValue }
    }

    func changePassword(of url: URL, _ change: PasswordChange, progress: ProgressHandler?) async throws {
        progress?(1)
        let error: Error? = {
            lock.lock(); defer { lock.unlock() }
            _requests.append(Request(url: url, change: change))
            return _error
        }()
        if let error = error ?? failures[url] { throw error }
        onChange?(url, change.securityLevel)
    }

    /// Per-file failures, and a hook so tests can mirror the file's new level elsewhere.
    var failures: [URL: Error] = [:]
    var onChange: ((URL, SecurityLevel) -> Void)?
}

/// Skips PBKDF2's deliberate slowness so tests can use the real Standard/High iteration counts.
struct FastTestKeyDeriver: KeyDeriving {
    func deriveKey(from password: String, parameters: KeyDerivationParameters) throws -> SymmetricKey {
        SymmetricKey(data: SHA256.hash(data: Data(password.utf8) + parameters.salt))
    }
}
