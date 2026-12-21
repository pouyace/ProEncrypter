import Combine
import EncryptionCore
import Foundation

/// Drives the main window: the file queue, the password, and the processing run.
@MainActor
final class EncryptionViewModel: ObservableObject {
    @Published private(set) var items: [FileItem] = []
    @Published private(set) var isProcessing = false
    @Published var password = "" { didSet { notePasswordUse() } }
    @Published var confirmation = "" { didSet { notePasswordUse() } }
    /// Presentation state for the file picker, so both the Browse button and ⌘O can open it.
    @Published var isFileImporterPresented = false
    /// The row last clicked; Space / ⌘Y preview it.
    /// The focused row: keyboard navigation, preview and ⌫ start from it.
    @Published private(set) var selectedItemID: FileItem.ID?
    /// Every selected row (⌘-click adds or removes one); always contains the focused row.
    @Published private(set) var selectedItemIDs: Set<FileItem.ID> = []
    /// An optional second secret used for every run, preview and verification; kept in memory only.
    @Published private(set) var keyfile: SelectedKeyfile?
    /// Why the last keyfile could not be used (empty, unreadable, not written).
    @Published var keyfileError: String?
    /// "Encrypt for": people to seal new files for instead of the password; empty uses the password.
    /// With several, each gets their own copy.
    @Published var recipients: [Contact] = []
    /// Names a sender's key from Contacts; set by the app (`ContactsModel.name(of:)`).
    var contactName: (PublicKeyCard) -> String? = { _ in nil }

    /// Re-names the senders shown in the list, e.g. after one was added to Contacts.
    /// Adds or removes `contact` from "Encrypt for".
    func toggleRecipient(_ contact: Contact) {
        if let index = recipients.firstIndex(where: { $0.id == contact.id }) {
            recipients.remove(at: index)
        } else {
            recipients.append(contact)
        }
    }

    func refreshSenders() {
        for index in items.indices {
            items[index].sender = items[index].sender?.renamed(using: contactName)
        }
    }
    /// The outcome of the last successful "Verify Integrity", shown until dismissed.
    @Published var verification: VerificationReport?

    private let processor: FileProcessing
    private let passwordChanger: PasswordChanging
    private let preferencesModel: PreferencesModel
    private let notifier: any BatchCompletionNotifying
    private var runTask: Task<Void, Never>?
    private let now: () -> Date
    private var lastPasswordUse: Date

    init(
        processor: FileProcessing = FileProcessingService(),
        preferencesModel: PreferencesModel,
        notifier: any BatchCompletionNotifying,
        passwordChanger: PasswordChanging = PasswordChangeService(),
        now: @escaping () -> Date = Date.init
    ) {
        self.processor = processor
        self.passwordChanger = passwordChanger
        self.preferencesModel = preferencesModel
        self.notifier = notifier
        self.now = now
        self.lastPasswordUse = now()
        // Settings live in their own window; the main window must redraw when they change.
        preferencesObservation = preferencesModel.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
    }

    private var preferencesObservation: AnyCancellable?

    // MARK: - Derived state

    var pendingItems: [FileItem] { items.filter { $0.status == .pending } }
    var selectedItem: FileItem? { items.first { $0.id == selectedItemID } }
    var hasFinishedItems: Bool { items.contains { $0.status.isFinished } }

    var passwordStrength: PasswordStrength { PasswordStrength.evaluate(password) }

    /// Confirmation is only required when something will be encrypted — a typo there would lock the file forever.
    /// Not when encrypting for a person: their key replaces the password.
    var requiresConfirmation: Bool { recipients.isEmpty && pendingItems.contains { $0.operation == .encrypt } }
    var passwordsMatch: Bool { password == confirmation }
    var showsMismatchWarning: Bool { requiresConfirmation && !confirmation.isEmpty && !passwordsMatch }

    var canStart: Bool {
        !isProcessing
            && !pendingItems.isEmpty
            && (password.isEmpty ? canRunWithRememberedPasswords : (!requiresConfirmation || passwordsMatch))
    }

    /// No pending file needs a typed password: saved passwords, files sent to "My Key", or new
    /// files sealed for the chosen person.
    var canRunWithRememberedPasswords: Bool {
        pendingItems.allSatisfy { item in
            switch item.operation {
            case .encrypt: return !recipients.isEmpty
            case .decrypt: return item.hasRememberedPassword || item.isForRecipient
            }
        }
    }

    var actionTitle: String {
        let pending = pendingItems
        let encryptCount = pending.filter { $0.operation == .encrypt }.count
        let decryptCount = pending.count - encryptCount
        let archives = preferencesModel.preferences.combinesIntoArchive && encryptCount >= 2
        switch (encryptCount, decryptCount) {
        case (0, 0): return String(localized: "Add files to begin")
        case (_, 0) where archives: return String(localized: "Encrypt \(Self.fileCount(encryptCount)) into One Archive")
        case (_, 0): return String(localized: "Encrypt \(Self.fileCount(encryptCount))")
        case (0, _): return String(localized: "Decrypt \(Self.fileCount(decryptCount))")
        default: return String(localized: "Process \(Self.fileCount(pending.count))")
        }
    }

    var overallProgress: Double {
        let active = items.filter { $0.status != .pending || isProcessing }
        guard !active.isEmpty else { return 0 }
        let total = active.reduce(0.0) { sum, item in
            switch item.status {
            case .processing(let progress): return sum + progress
            case .completed, .failed, .cancelled: return sum + 1
            case .pending: return sum
            }
        }
        return total / Double(active.count)
    }

    // MARK: - Queue management

    func add(_ urls: [URL]) {
        let known = Set(items.map(\.url))
        let newItems = processor.expandSelection(urls)
            .filter { !known.contains($0) }
            .map(makeItem(for:))
        items.append(contentsOf: newItems)
    }

    private func makeItem(for url: URL) -> FileItem {
        let inspection = processor.inspect(url)
        var item = FileItem(url: url, operation: inspection.operation, byteCount: Self.size(of: url))
        item.apply(inspection)
        return item
    }

    /// Deletes the saved Keychain password of an encrypted file.
    func forgetPassword(for item: FileItem) {
        processor.forgetPassword(for: item.url)
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].hasRememberedPassword = false
    }

    /// Re-reads a file's saved-password state and security level, e.g. after its password changed.
    func refreshInspection(for url: URL) {
        let inspection = processor.inspect(url)
        for index in items.indices where items[index].url == url {
            items[index].apply(inspection)
        }
    }

    /// Selects `item` alone, or with `extending` (⌘-click) toggles it in the current selection.
    func select(_ item: FileItem, extending: Bool = false) {
        guard extending else {
            focus(item.id)
            return
        }
        if selectedItemIDs.contains(item.id) {
            selectedItemIDs.remove(item.id)
            if selectedItemID == item.id {
                selectedItemID = items.first { selectedItemIDs.contains($0.id) }?.id
            }
        } else {
            selectedItemIDs.insert(item.id)
            selectedItemID = item.id
        }
    }

    func isSelected(_ item: FileItem) -> Bool {
        selectedItemIDs.contains(item.id)
    }

    /// The files a "Change Password…" on `item` applies to: the whole selection when `item` is part
    /// of it (every selected encrypted file that is ready), otherwise just `item`.
    func passwordChangeGroup(for item: FileItem) -> [FileItem] {
        guard isSelected(item) else { return [item] }
        let group = items.filter { isSelected($0) && $0.operation == .decrypt && $0.status == .pending }
        return group.isEmpty ? [item] : group
    }

    private func focus(_ id: FileItem.ID?) {
        selectedItemID = id
        selectedItemIDs = id.map { [$0] } ?? []
    }

    /// Moves the selection by `offset` rows, starting at the first/last row when nothing is selected.
    func moveSelection(by offset: Int) {
        guard !items.isEmpty else { return }
        guard let current = items.firstIndex(where: { $0.id == selectedItemID }) else {
            focus((offset >= 0 ? items.first : items.last)?.id)
            return
        }
        let target = min(max(current + offset, 0), items.count - 1)
        focus(items[target].id)
    }

    /// Removes the selected rows and selects the one that takes the focused row's place, Finder style.
    func removeSelected() {
        guard let index = items.firstIndex(where: { $0.id == selectedItemID }) else { return }
        let countBefore = items.count
        items.filter(isSelected).forEach(remove)
        guard items.count < countBefore else { return }   // not removable right now
        focus(items.isEmpty ? nil : items[min(index, items.count - 1)].id)
    }

    func remove(_ item: FileItem) {
        guard !isProcessing || item.status.isFinished else { return }
        items.removeAll { $0.id == item.id }
    }

    func clearFinished() {
        items.removeAll { $0.status.isFinished }
    }

    func removeAll() {
        guard !isProcessing else { return }
        items.removeAll()
    }

    func requestFileImport() {
        guard !isProcessing else { return }
        isFileImporterPresented = true
    }

    // MARK: - Password

    /// Fills both fields with a fresh strong password and returns it so the view can copy it.
    @discardableResult
    func generatePassword() -> String {
        let generated = PasswordGenerator.generate()
        password = generated
        confirmation = generated
        return generated
    }

    // MARK: - Password auto-clear

    /// Wipes both password fields, the keyfile, and which keyfile opened which file.
    func clearPassword() {
        password = ""
        confirmation = ""
        keyfile = nil
        for index in items.indices { items[index].openingKeyfileName = nil }
    }

    // MARK: - Keyfile

    /// Uses the file at `url` as keyfile. Only its digest is kept; the file is not modified.
    func useKeyfile(at url: URL) {
        // A file picked on iOS (Files, iCloud Drive) is readable only inside this scope.
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        do {
            keyfile = SelectedKeyfile(url: url, keyfile: try Keyfile(contentsOf: url))
            keyfileError = nil
            preferencesModel.rememberKeyfile(at: url)
            notePasswordUse()
        } catch {
            keyfileError = error.localizedDescription
        }
    }

    /// Writes a new random keyfile to `url` (readable by the user only) and starts using it.
    func createKeyfile(at url: URL) {
        do {
            // Exclusive create (O_EXCL): an existing file is never replaced. Foundation does not
            // allow combining this with `.atomic`; for 64 bytes there is no partial state to fear.
            try Keyfile.generateContents().write(to: url, options: .withoutOverwriting)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            useKeyfile(at: url)
        } catch {
            keyfileError = error.localizedDescription
        }
    }

    /// The remembered keyfile offered for one-click reuse while none is chosen.
    var lastKeyfileName: String? { keyfile == nil ? preferencesModel.lastKeyfileName : nil }

    /// Reads the remembered keyfile again (its digest is never stored).
    func useLastKeyfile() {
        guard let url = preferencesModel.lastKeyfileLocation() else {
            keyfileError = String(localized: "The last keyfile was not found. Is its drive connected?")
            return
        }
        useKeyfile(at: url)
    }

    /// Records that the current keyfile just opened `url` (shown in the row's keyfile badge).
    /// Switching keyfiles by hand keeps these names; that is when telling them apart helps.
    func noteOpened(_ url: URL) {
        guard let name = keyfile?.name else { return }
        for index in items.indices where items[index].url == url && items[index].requiresKeyfile {
            items[index].openingKeyfileName = name
        }
    }

    func clearKeyfile() {
        keyfile = nil
        keyfileError = nil
    }

    /// Pending files that cannot be opened until a keyfile is chosen.
    var itemsNeedingKeyfile: [FileItem] {
        keyfile == nil ? pendingItems.filter(\.requiresKeyfile) : []
    }

    /// Clears the password once it has gone unused for longer than the user's setting.
    /// Called periodically; a run in progress keeps its own copy, so clearing never disturbs it.
    func clearPasswordIfIdle() {
        guard let timeout = preferencesModel.preferences.passwordAutoClear.timeout,
              !password.isEmpty || !confirmation.isEmpty || keyfile != nil,
              now().timeIntervalSince(lastPasswordUse) >= timeout else { return }
        clearPassword()
    }

    /// The Mac is going to sleep or the screen locked: nobody is watching the window.
    /// Returns whether passwords were cleared, so other password fields can follow suit.
    @discardableResult
    func systemDidLock() -> Bool {
        guard preferencesModel.preferences.passwordAutoClear != .never else { return false }
        clearPassword()
        return true
    }

    private func notePasswordUse() {
        lastPasswordUse = now()
    }

    // MARK: - Processing

    /// Starts processing every pending file. The returned task lets callers (and tests) await the run.
    @discardableResult
    func start() -> Task<Void, Never>? {
        guard canStart else { return nil }
        notePasswordUse()
        let task = Task { await processPendingItems() }
        runTask = task
        return task
    }

    func cancel() {
        runTask?.cancel()
    }

    // MARK: - Upgrading weaker files

    /// Pending encrypted files locked at a lower level than the current setting.
    var weakerItems: [FileItem] {
        let level = preferencesModel.preferences.securityLevel
        return pendingItems.filter { $0.operation == .decrypt && $0.isWeaker(than: level) }
    }

    /// Each weaker file needs either the typed password or a saved one.
    var canUpgradeWeakerFiles: Bool {
        !isProcessing
            && !weakerItems.isEmpty
            && weakerItems.allSatisfy { !password.isEmpty || $0.hasRememberedPassword }
    }

    var upgradeTitle: String {
        let count = weakerItems.count
        return count == 1
            ? String(localized: "Upgrade 1 Weaker File")
            : String(localized: "Upgrade \(count) Weaker Files")
    }

    /// Re-encrypts every weaker file at the current level, keeping its password. Rows show
    /// progress like any run and return to *pending* afterwards: the file is still encrypted.
    @discardableResult
    func upgradeWeakerFiles() -> Task<Void, Never>? {
        guard canUpgradeWeakerFiles else { return nil }
        notePasswordUse()
        let targets = weakerItems
        let password = password
        let keyfile = keyfile?.keyfile
        let preferences = preferencesModel.preferences

        let task = Task {
            isProcessing = true
            defer {
                isProcessing = false
                runTask = nil
            }
            let clock = ContinuousClock()
            let startedAt = clock.now
            var summary = BatchSummary()
            for item in targets {
                guard !Task.isCancelled else {
                    summary.cancelled += 1
                    continue
                }
                let outcome = await run([item.id], whenDone: { _ in .pending }, whenCancelled: .pending) { [passwordChanger] progress in
                    let upgrade = PasswordChange(
                        oldPassword: password,
                        newPassword: nil,
                        securityLevel: preferences.securityLevel,
                        remembersPassword: preferences.remembersPasswords,
                        keyfile: keyfile
                    )
                    try await passwordChanger.changePassword(of: item.url, upgrade, progress: progress)
                    return item.url
                }
                summary.record(outcome, as: \.upgraded)
                refreshInspection(for: item.url)
                if outcome == .succeeded { noteOpened(item.url) }
            }
            summary.duration = clock.now - startedAt
            notifier.batchDidFinish(summary)
        }
        runTask = task
        return task
    }

    // MARK: - Text blocks

    /// The encrypted file behind a row: one waiting to be decrypted, or a finished encryption's result.
    func encryptedFile(of item: FileItem) -> URL? {
        switch (item.operation, item.status) {
        case (.decrypt, .pending): return item.url
        case (.encrypt, .completed(let output)): return output
        default: return nil
        }
    }

    /// Small encrypted files can be copied as a text block, to paste into a chat or an email.
    func canCopyAsTextBlock(_ item: FileItem) -> Bool {
        encryptedFile(of: item).map(TextArmor.fitsInBlock(fileAt:)) ?? false
    }

    /// The row's encrypted file as a text block; it stays encrypted, so it is no secret.
    func textBlock(for item: FileItem) -> String? {
        guard canCopyAsTextBlock(item), let url = encryptedFile(of: item) else { return nil }
        return try? TextArmor.block(forEncryptedFileAt: url)
    }

    // MARK: - Verify

    /// A ready encrypted file can be checked with the typed or its saved password.
    func canVerify(_ item: FileItem) -> Bool {
        !isProcessing
            && item.operation == .decrypt
            && item.status == .pending
            && (!password.isEmpty || item.hasRememberedPassword)
    }

    /// Reads the whole file with the password and authenticates every byte, writing nothing.
    /// The row shows progress like a run and returns to *pending*; a wrong password or damage
    /// marks it failed with the reason, success opens a report.
    @discardableResult
    func verify(_ item: FileItem) -> Task<Void, Never>? {
        guard canVerify(item) else { return nil }
        notePasswordUse()
        let password = password
        let keyfile = keyfile?.keyfile

        let task = Task {
            isProcessing = true
            defer {
                isProcessing = false
                runTask = nil
            }
            var info: VerifiedFileInfo?
            await run([item.id], whenDone: { _ in .pending }, whenCancelled: .pending) { [processor] progress in
                info = try await processor.verify(item.url, password: password, keyfile: keyfile, progress: progress)
                return item.url
            }
            if let info {
                verification = VerificationReport(fileName: item.name, contents: info)
                noteOpened(item.url)
            }
        }
        runTask = task
        return task
    }

    private func processPendingItems() async {
        isProcessing = true
        defer {
            isProcessing = false
            runTask = nil
        }

        let clock = ContinuousClock()
        let startedAt = clock.now
        let batch = pendingItems
        let settings = makeSettings()
        let plan = Self.plan(batch, combiningIntoArchive: preferencesModel.preferences.combinesIntoArchive)

        if !plan.archived.isEmpty {
            let urls = plan.archived.map(\.url)
            await run(plan.archived.map(\.id)) { [processor] progress in
                try await processor.encryptArchive(urls, named: Self.archiveName(), settings: settings, progress: progress)
            }
        }
        for item in plan.individual {
            if Task.isCancelled {
                updateStatus(of: item.id, to: .cancelled)
                continue
            }
            // Read before decrypting (the original may be removed), shown only if it opens.
            let sender = item.operation == .decrypt ? processor.sender(ofEncryptedFileAt: item.url) : nil
            let outcome = await run([item.id]) { [processor] progress in
                try await processor.process(item.url, operation: item.operation, settings: settings, progress: progress)
            }
            if outcome == .succeeded, let sender, let index = items.firstIndex(where: { $0.id == item.id }) {
                items[index].sender = MessageSender(card: sender, contactName: contactName(sender))
            }
        }

        if !items.contains(where: { $0.status == .pending }) {
            confirmation = ""
        }
        let batchIDs = Set(batch.map(\.id))
        notifier.batchDidFinish(BatchSummary(
            items: items.filter { batchIDs.contains($0.id) },
            duration: clock.now - startedAt
        ))
    }

    /// Which items go into a shared archive and which are processed one by one.
    static func plan(_ batch: [FileItem], combiningIntoArchive: Bool) -> (archived: [FileItem], individual: [FileItem]) {
        let encryptions = batch.filter { $0.operation == .encrypt }
        // A one-file "archive" would only add a folder around it on decryption.
        guard combiningIntoArchive, encryptions.count >= 2 else { return ([], batch) }
        return (encryptions, batch.filter { $0.operation == .decrypt })
    }

    /// Runs one unit of work that produces a single output for `ids`, keeping their status in sync.
    /// The outcome mappings let a run that leaves files in place (an upgrade) return rows to pending,
    /// so the returned outcome — not the row status — says how the work ended.
    @discardableResult
    private func run(
        _ ids: [FileItem.ID],
        whenDone: (URL) -> FileItem.Status = { .completed(output: $0) },
        whenCancelled: FileItem.Status = .cancelled,
        work: (@escaping ProgressHandler) async throws -> URL
    ) async -> RunOutcome {
        ids.forEach { updateStatus(of: $0, to: .processing(progress: 0)) }
        let progress: ProgressHandler = { [weak self] value in
            Task { @MainActor in ids.forEach { self?.updateProgress(of: $0, to: value) } }
        }
        let status: FileItem.Status
        let outcome: RunOutcome
        do {
            status = whenDone(try await work(progress))
            outcome = .succeeded
        } catch is CancellationError {
            status = whenCancelled
            outcome = .cancelled
        } catch {
            status = .failed(message: error.localizedDescription)
            outcome = .failed
        }
        ids.forEach { updateStatus(of: $0, to: status) }
        return outcome
    }

    private static func archiveName(date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")  // stable, Gregorian, ASCII digits in file names
        formatter.dateFormat = "yyyy-MM-dd HH.mm"
        // Not interpolated: localized interpolation adds invisible bidi marks, which must not end up in a file name.
        return String(localized: "Encrypted Files") + " " + formatter.string(from: date)
    }

    /// Snapshot of the password and preferences, taken once so a run is unaffected by later edits.
    private func makeSettings() -> ProcessingSettings {
        let preferences = preferencesModel.preferences
        return ProcessingSettings(
            password: password,
            outputDirectory: preferences.outputDirectory,
            encryptionOptions: EncryptionOptions(
                hidesFileName: preferences.hidesFileNames,
                removesOriginal: preferences.removesOriginals,
                hidesFileSize: preferences.hidesFileSizes
            ),
            securityLevel: preferences.securityLevel,
            remembersPassword: preferences.remembersPasswords,
            keyfile: keyfile?.keyfile,
            recipients: recipients.compactMap { contact in contact.card.map { Recipient(name: contact.name, card: $0) } }
        )
    }

    private func updateProgress(of id: FileItem.ID, to value: Double) {
        // Late progress callbacks must not overwrite a finished state.
        guard let index = items.firstIndex(where: { $0.id == id }),
              case .processing = items[index].status else { return }
        items[index].status = .processing(progress: value)
    }

    private func updateStatus(of id: FileItem.ID, to status: FileItem.Status) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].status = status
    }

    // MARK: - Helpers

    private static func fileCount(_ count: Int) -> String {
        count == 1 ? String(localized: "1 File") : String(localized: "\(count) Files")
    }

    private static func size(of url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
    }
}
