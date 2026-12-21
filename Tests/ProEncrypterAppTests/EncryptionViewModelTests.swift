import EncryptionCore
import XCTest
@testable import ProEncrypterApp

@MainActor
final class EncryptionViewModelTests: XCTestCase {
    private var processor: FakeFileProcessor!
    private var preferences: PreferencesModel!
    private var notifier: RecordingNotifier!
    private var viewModel: EncryptionViewModel!

    private let photo = URL(fileURLWithPath: "/tmp/photo.jpg")
    private let movie = URL(fileURLWithPath: "/tmp/movie.mov")
    private let locked = URL(fileURLWithPath: "/tmp/secret.pxenc")

    override func setUp() async throws {
        processor = FakeFileProcessor(encryptedFiles: [locked])
        preferences = PreferencesModel(store: PreferencesStore(defaults: .ephemeral()))
        notifier = RecordingNotifier()
        viewModel = EncryptionViewModel(processor: processor, preferencesModel: preferences, notifier: notifier)
    }

    // MARK: - Queue

    func testAddingDetectsOperationAndIgnoresDuplicates() {
        viewModel.add([photo, locked])
        viewModel.add([photo])

        XCTAssertEqual(viewModel.items.map(\.url), [photo, locked])
        XCTAssertEqual(viewModel.items.map(\.operation), [.encrypt, .decrypt])
    }

    func testActionTitleDescribesPendingWork() {
        XCTAssertEqual(viewModel.actionTitle, "Add files to begin")
        viewModel.add([photo])
        XCTAssertEqual(viewModel.actionTitle, "Encrypt 1 File")
        viewModel.add([movie])
        XCTAssertEqual(viewModel.actionTitle, "Encrypt 2 Files")
        viewModel.add([locked])
        XCTAssertEqual(viewModel.actionTitle, "Process 3 Files")
    }

    // MARK: - Password rules

    func testEncryptingRequiresMatchingConfirmation() {
        viewModel.add([photo])
        viewModel.password = "hunter2-hunter2"
        XCTAssertTrue(viewModel.requiresConfirmation)
        XCTAssertFalse(viewModel.canStart)

        viewModel.confirmation = "typo"
        XCTAssertTrue(viewModel.showsMismatchWarning)
        XCTAssertFalse(viewModel.canStart)

        viewModel.confirmation = "hunter2-hunter2"
        XCTAssertTrue(viewModel.canStart)
    }

    func testDecryptingNeedsNoConfirmation() {
        viewModel.add([locked])
        viewModel.password = "anything"
        XCTAssertFalse(viewModel.requiresConfirmation)
        XCTAssertTrue(viewModel.canStart)
    }

    func testAFileSentToMyKeyNamesItsSenderOnceItOpens() async {
        let sara = IdentityKey.generate().publicCard
        let stranger = IdentityKey.generate().publicCard
        let other = URL(fileURLWithPath: "/tmp/other.pxenc")
        processor = FakeFileProcessor(encryptedFiles: [locked, other])
        processor.senders = [locked: sara, other: stranger]
        viewModel = EncryptionViewModel(processor: processor, preferencesModel: preferences, notifier: notifier)
        viewModel.contactName = { $0 == sara ? "Sara" : nil }
        viewModel.add([locked, other])
        XCTAssertNil(viewModel.items[0].sender, "not before it has opened")

        viewModel.password = "x"
        await viewModel.start()?.value

        XCTAssertEqual(viewModel.items[0].sender, MessageSender(card: sara, contactName: "Sara"))
        XCTAssertEqual(viewModel.items[1].sender?.isKnown, false)
        XCTAssertEqual(viewModel.items[1].sender?.fingerprint, stranger.fingerprint)
    }

    func testAddingAnUnknownSenderRenamesItsLabel() async {
        let stranger = IdentityKey.generate().publicCard
        processor.senders = [locked: stranger]
        viewModel.add([locked])
        viewModel.password = "x"
        await viewModel.start()?.value
        let unknown = try? XCTUnwrap(viewModel.items[0].sender)
        XCTAssertEqual(unknown?.isKnown, false)
        XCTAssertEqual(unknown?.keyText, stranger.text, "enough to add the contact")

        viewModel.contactName = { $0 == stranger ? "Reza" : nil }
        viewModel.refreshSenders()
        XCTAssertEqual(viewModel.items[0].sender, MessageSender(card: stranger, contactName: "Reza"))
    }

    func testAFileThatFailsToOpenShowsNoSender() async {
        processor.senders = [locked: IdentityKey.generate().publicCard]
        processor.failingFiles = [locked]
        viewModel.add([locked])
        viewModel.password = "x"
        await viewModel.start()?.value
        XCTAssertNil(viewModel.items[0].sender)
    }

    func testGeneratedPasswordFillsBothFields() {
        let generated = viewModel.generatePassword()
        XCTAssertEqual(viewModel.password, generated)
        XCTAssertEqual(viewModel.confirmation, generated)
        XCTAssertEqual(viewModel.passwordStrength, .strong)
    }

    // MARK: - Processing

    func testRunCompletesItemsAndPassesPreferences() async {
        preferences.preferences.hidesFileNames = true
        preferences.preferences.hidesFileSizes = true
        preferences.preferences.securityLevel = .high
        viewModel.add([photo, locked])
        viewModel.generatePassword()

        await viewModel.start()?.value

        XCTAssertEqual(viewModel.items.map(\.status), [
            .completed(output: FakeFileProcessor.output(for: photo)),
            .completed(output: FakeFileProcessor.output(for: locked))
        ])
        let settings = processor.receivedSettings
        XCTAssertEqual(settings.count, 2)
        XCTAssertEqual(settings.first?.encryptionOptions.hidesFileName, true)
        XCTAssertEqual(settings.first?.encryptionOptions.hidesFileSize, true)
        XCTAssertEqual(settings.first?.securityLevel, .high)
        XCTAssertFalse(viewModel.isProcessing)
    }

    func testFailureIsReportedPerFileAndOthersContinue() async {
        processor.failingFiles = [photo]
        viewModel.add([photo, movie])
        viewModel.generatePassword()

        await viewModel.start()?.value

        XCTAssertEqual(viewModel.items[0].status, .failed(message: EncryptionError.wrongPassword.localizedDescription))
        XCTAssertEqual(viewModel.items[1].status, .completed(output: FakeFileProcessor.output(for: movie)))
        XCTAssertTrue(viewModel.hasFinishedItems)
    }

    func testFinishedRunIsSummarisedOnce() async throws {
        processor.failingFiles = [movie]
        viewModel.add([photo, movie, locked])
        viewModel.generatePassword()

        await viewModel.start()?.value

        XCTAssertEqual(notifier.summaries.count, 1)
        let summary = try XCTUnwrap(notifier.summaries.first)
        XCTAssertEqual([summary.encrypted, summary.decrypted, summary.failed], [1, 1, 1])
    }

    func testSummaryOnlyCountsTheCurrentRun() async throws {
        viewModel.add([locked])
        viewModel.password = "pw"
        await viewModel.start()?.value
        viewModel.add([photo])
        viewModel.generatePassword()
        await viewModel.start()?.value

        let last = try XCTUnwrap(notifier.summaries.last)
        XCTAssertEqual([last.encrypted, last.decrypted], [1, 0])
    }

    // MARK: - Archive mode

    func testArchiveModeEncryptsAllPlainFilesTogetherAndDecryptsOthersIndividually() async {
        preferences.preferences.combinesIntoArchive = true
        viewModel.add([photo, movie, locked])
        viewModel.generatePassword()

        await viewModel.start()?.value

        XCTAssertEqual(processor.archivedBatches, [[photo, movie]])
        XCTAssertEqual(viewModel.items[0].status, .completed(output: FakeFileProcessor.archiveOutput))
        XCTAssertEqual(viewModel.items[1].status, .completed(output: FakeFileProcessor.archiveOutput))
        XCTAssertEqual(viewModel.items[2].status, .completed(output: FakeFileProcessor.output(for: locked)))
        XCTAssertEqual(processor.receivedSettings.count, 1, "Only the encrypted file went through single processing")
    }

    func testSingleFileIsNeverWrappedInAnArchive() {
        let item = FileItem(url: photo, operation: .encrypt, byteCount: 1)
        let plan = EncryptionViewModel.plan([item], combiningIntoArchive: true)
        XCTAssertTrue(plan.archived.isEmpty)
        XCTAssertEqual(plan.individual.map(\.url), [photo])
    }

    func testArchiveTitle() {
        preferences.preferences.combinesIntoArchive = true
        viewModel.add([photo, movie])
        XCTAssertEqual(viewModel.actionTitle, "Encrypt 2 Files into One Archive")
    }

    // MARK: - Saved passwords

    func testSavedPasswordsLetEncryptedFilesStartWithoutTyping() {
        let other = URL(fileURLWithPath: "/tmp/other.pxenc")
        processor = FakeFileProcessor(encryptedFiles: [locked, other])
        processor.rememberedFiles = [locked]
        viewModel = EncryptionViewModel(processor: processor, preferencesModel: preferences, notifier: notifier)

        viewModel.add([locked])
        XCTAssertTrue(viewModel.items[0].hasRememberedPassword)
        XCTAssertTrue(viewModel.canStart, "No password needed when every file's password is saved")

        viewModel.add([other])
        XCTAssertFalse(viewModel.canStart, "One file without a saved password needs a typed one")
        viewModel.password = "typed"
        XCTAssertTrue(viewModel.canStart)
    }

    func testPlainFilesNeverClaimASavedPassword() {
        processor.rememberedFiles = [photo]
        viewModel.add([photo])
        XCTAssertFalse(viewModel.items[0].hasRememberedPassword)
        XCTAssertFalse(viewModel.canStart)
    }

    func testForgettingASavedPassword() {
        processor.rememberedFiles = [locked]
        viewModel.add([locked])

        viewModel.forgetPassword(for: viewModel.items[0])

        XCTAssertFalse(viewModel.items[0].hasRememberedPassword)
        XCTAssertTrue(processor.rememberedFiles.isEmpty)
        XCTAssertFalse(viewModel.canStart)
    }

    func testKeychainPreferenceReachesTheProcessor() async {
        preferences.preferences.remembersPasswords = true
        viewModel.add([photo])
        viewModel.generatePassword()

        await viewModel.start()?.value

        XCTAssertEqual(processor.receivedSettings.first?.remembersPassword, true)
    }

    func testFileImportRequestOpensPicker() {
        viewModel.requestFileImport()
        XCTAssertTrue(viewModel.isFileImporterPresented)
    }

    func testStartWithoutPasswordDoesNothing() {
        viewModel.add([photo])
        XCTAssertNil(viewModel.start())
        XCTAssertEqual(processor.receivedSettings.count, 0)
    }

    func testClearFinishedKeepsPendingItems() async {
        viewModel.add([locked])
        viewModel.password = "pw"
        await viewModel.start()?.value
        viewModel.add([photo])

        viewModel.clearFinished()
        XCTAssertEqual(viewModel.items.map(\.url), [photo])
    }
}

// MARK: - Test doubles

final class FakePreviewer: FilePreviewing, @unchecked Sendable {
    private let lock = NSLock()
    private var _requests: [URL] = []
    private var _error: Error?
    private var _extractions: [(url: URL, selection: Set<String>, password: String)] = []
    /// What `preview` returns; a small text file unless a test sets an archive.
    var content: PreviewContent = .file(DecryptedContent(fileName: "notes.txt", data: Data("hello".utf8)))

    var extractions: [(url: URL, selection: Set<String>, password: String)] {
        lock.lock(); defer { lock.unlock() }
        return _extractions
    }

    var requests: [URL] {
        lock.lock(); defer { lock.unlock() }
        return _requests
    }

    var error: Error? {
        get { lock.lock(); defer { lock.unlock() }; return _error }
        set { lock.lock(); defer { lock.unlock() }; _error = newValue }
    }

    func preview(_ url: URL, password: String, keyfile: Keyfile?) async throws -> PreviewContent {
        let error: Error? = {
            lock.lock(); defer { lock.unlock() }
            _requests.append(url)
            return _error
        }()
        if let error { throw error }
        return content
    }

    func previewEntry(_ entryPath: String, of url: URL, password: String, keyfile: Keyfile?) async throws -> DecryptedContent {
        let error: Error? = {
            lock.lock(); defer { lock.unlock() }
            return _error
        }()
        if let error { throw error }
        return DecryptedContent(fileName: (entryPath as NSString).lastPathComponent, data: Data("inside".utf8))
    }

    func extract(_ url: URL, selection: Set<String>, into directory: URL, password: String, keyfile: Keyfile?) async throws -> URL {
        let error: Error? = {
            lock.lock(); defer { lock.unlock() }
            _extractions.append((url, selection, password))
            return _error
        }()
        if let error { throw error }
        return directory.appendingPathComponent("secret")
    }
}

@MainActor
final class RecordingNotifier: BatchCompletionNotifying {
    private(set) var summaries: [BatchSummary] = []

    func batchDidFinish(_ summary: BatchSummary) {
        summaries.append(summary)
    }
}

/// Records requests and returns predictable outputs without touching the disk.
final class FakeFileProcessor: FileProcessing, @unchecked Sendable {
    private let lock = NSLock()
    private let encryptedFiles: Set<URL>
    private var _failingFiles: Set<URL> = []
    private var _rememberedFiles: Set<URL> = []
    private var _receivedSettings: [ProcessingSettings] = []

    init(encryptedFiles: Set<URL> = []) {
        self.encryptedFiles = encryptedFiles
    }

    var failingFiles: Set<URL> {
        get { locked { _failingFiles } }
        set { locked { _failingFiles = newValue } }
    }

    var receivedSettings: [ProcessingSettings] { locked { _receivedSettings } }

    var rememberedFiles: Set<URL> {
        get { locked { _rememberedFiles } }
        set { locked { _rememberedFiles = newValue } }
    }


    func forgetPassword(for url: URL) { locked { _ = _rememberedFiles.remove(url) } }

    static func output(for url: URL) -> URL { url.appendingPathExtension("out") }

    func expandSelection(_ urls: [URL]) -> [URL] { urls }

    var securityLevels: [URL: SecurityLevel] = [:]

    var keyfileFiles: Set<URL> = []

    var senders: [URL: PublicKeyCard] = [:]
    func sender(ofEncryptedFileAt url: URL) -> PublicKeyCard? { senders[url] }

    func inspect(_ url: URL) -> FileInspection {
        FileInspection(
            operation: encryptedFiles.contains(url) ? .decrypt : .encrypt,
            securityLevel: securityLevels[url],
            hasRememberedPassword: rememberedFiles.contains(url),
            requiresKeyfile: keyfileFiles.contains(url)
        )
    }

    func process(
        _ url: URL,
        operation: FileItem.Operation,
        settings: ProcessingSettings,
        progress: @escaping ProgressHandler
    ) async throws -> URL {
        let shouldFail = locked { () -> Bool in
            _receivedSettings.append(settings)
            return _failingFiles.contains(url)
        }
        progress(1)
        if shouldFail { throw EncryptionError.wrongPassword }
        return Self.output(for: url)
    }

    private var _verifiedFiles: [(url: URL, password: String)] = []
    var verifiedFiles: [(url: URL, password: String)] { locked { _verifiedFiles } }

    private var _verifiedKeyfiles: [Keyfile?] = []
    var verifiedKeyfiles: [Keyfile?] { locked { _verifiedKeyfiles } }

    func verify(
        _ url: URL,
        password: String,
        keyfile: Keyfile?,
        progress: @escaping ProgressHandler
    ) async throws -> VerifiedFileInfo {
        locked { _verifiedKeyfiles.append(keyfile) }
        let shouldFail = locked { () -> Bool in
            _verifiedFiles.append((url, password))
            return _failingFiles.contains(url)
        }
        progress(1)
        if shouldFail { throw EncryptionError.corruptedFile }
        return VerifiedFileInfo(originalFileName: "inside.jpg", originalByteCount: 1_500_000)
    }

    static let archiveOutput = URL(fileURLWithPath: "/tmp/archive.pxbundle.pxenc")
    private var _archivedBatches: [[URL]] = []
    var archivedBatches: [[URL]] { locked { _archivedBatches } }

    func encryptArchive(
        _ urls: [URL],
        named name: String,
        settings: ProcessingSettings,
        progress: @escaping ProgressHandler
    ) async throws -> URL {
        locked { _archivedBatches.append(urls) }
        progress(1)
        return Self.archiveOutput
    }

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
}

extension UserDefaults {
    /// A throw-away defaults domain so tests never touch the real preferences.
    static func ephemeral() -> UserDefaults {
        let suite = "ProEncrypterTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }
}

@MainActor
final class SavedPasswordRefreshTests: XCTestCase {
    func testPlainFilesNeverCarryEncryptedDetails() {
        let photo = URL(fileURLWithPath: "/tmp/photo.jpg")
        let processor = FakeFileProcessor()
        processor.securityLevels = [photo: .high]
        processor.rememberedFiles = [photo]
        let viewModel = EncryptionViewModel(
            processor: processor,
            preferencesModel: PreferencesModel(store: PreferencesStore(defaults: .ephemeral())),
            notifier: RecordingNotifier()
        )
        viewModel.add([photo])
        XCTAssertNil(viewModel.items[0].securityLevel)
        XCTAssertFalse(viewModel.items[0].hasRememberedPassword)
    }

    func testRefreshPicksUpAChangedSavedPassword() {
        let locked = URL(fileURLWithPath: "/tmp/secret.pxenc")
        let processor = FakeFileProcessor(encryptedFiles: [locked])
        let viewModel = EncryptionViewModel(
            processor: processor,
            preferencesModel: PreferencesModel(store: PreferencesStore(defaults: .ephemeral())),
            notifier: RecordingNotifier()
        )
        viewModel.add([locked])
        XCTAssertFalse(viewModel.items[0].hasRememberedPassword)

        processor.rememberedFiles = [locked]
        processor.securityLevels = [locked: .maximum]
        viewModel.refreshInspection(for: locked)
        XCTAssertTrue(viewModel.items[0].hasRememberedPassword)
        XCTAssertEqual(viewModel.items[0].securityLevel, .maximum)
    }
}
