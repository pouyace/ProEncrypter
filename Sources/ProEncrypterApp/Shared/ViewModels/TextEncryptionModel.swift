import EncryptionCore
import Foundation

/// State of the "Encrypt or Decrypt Text" sheet. Whether it encrypts or decrypts follows from
/// the input: a pasted ProEncrypter block, in any style, is decrypted; anything else is encrypted.
@MainActor
final class TextEncryptionModel: ObservableObject {
    enum Mode: Equatable {
        case encrypt, decrypt
    }

    @Published var isPresented = false
    /// Editing the input invalidates the previous result.
    @Published var input = "" { didSet { if input != oldValue { clearResult() } } }
    @Published var password = ""
    /// "Encrypt for": seal new messages for this person instead of the password.
    /// Changing it invalidates an encrypted result, which was sealed for someone else.
    @Published var recipient: Contact? { didSet { if recipient != oldValue, mode == .encrypt { clearResult() } } }
    @Published private(set) var result: String?
    /// Who sent the decrypted message, when it was sent to My Key.
    @Published private(set) var sender: MessageSender?
    /// Names a sender's key from Contacts; set by the app.
    var contactName: (PublicKeyCard) -> String? = { _ in nil }

    /// Re-names the sender shown, e.g. after it was added to Contacts.
    func refreshSender() {
        sender = sender?.renamed(using: contactName)
    }
    @Published private(set) var errorMessage: String?
    @Published private(set) var isWorking = false
    /// Receives a block saved as a file (`saveBlockAsFile`), e.g. to add it to the queue.
    var onBlockSaved: (URL) -> Void = { _ in }

    private let sealer: TextSealing
    private let preferencesModel: PreferencesModel
    private let keyfileProvider: @MainActor () -> SelectedKeyfile?

    /// `keyfileProvider` reads the main window's keyfile, so text and files share one choice.
    init(
        sealer: TextSealing = TextEncryptionService(),
        preferencesModel: PreferencesModel,
        keyfileProvider: @escaping @MainActor () -> SelectedKeyfile? = { nil }
    ) {
        self.sealer = sealer
        self.preferencesModel = preferencesModel
        self.keyfileProvider = keyfileProvider
    }

    /// Used for both directions: an encrypted block then needs it too, so the recipient must have it.
    var keyfile: SelectedKeyfile? { keyfileProvider() }

    var mode: Mode { BlockStyle.style(of: input) == nil ? .encrypt : .decrypt }

    /// How blocks are written; remembered between launches. Changing it re-writes an encrypted
    /// result in the new style at once: every style holds the same container, so nothing is
    /// encrypted again and the password is not needed.
    var style: BlockStyle {
        get { preferencesModel.preferences.blockStyle }
        set {
            guard newValue != style else { return }
            objectWillChange.send()
            preferencesModel.preferences.blockStyle = newValue
            if mode == .encrypt, let result {
                self.result = BlockStyle.container(in: result).map(newValue.encode)
            }
        }
    }
    /// A password is needed unless the message is for a person, or the block was sent to My Key.
    var needsPassword: Bool {
        switch mode {
        case .encrypt: return recipient == nil
        case .decrypt: return !TextEncryptor.isForRecipient(input)
        }
    }

    var canRun: Bool { !isWorking && !input.isEmpty && (!password.isEmpty || !needsPassword) }

    func present() {
        isPresented = true
    }

    /// Text from another app (Services menu): shown ready to encrypt — or, if it is a block,
    /// to decrypt. The password is kept if one was already typed; nothing runs by itself.
    func receive(_ text: String) {
        guard !isWorking else { return }
        input = text
        present()
    }

    @discardableResult
    func run() -> Task<Void, Never>? {
        guard canRun else { return nil }
        let input = input
        let password = password
        let mode = mode
        let level = preferencesModel.preferences.securityLevel
        let style = style
        let keyfile = keyfile?.keyfile
        let recipient = recipient?.card
        isWorking = true
        clearResult()

        return Task {
            defer { isWorking = false }
            do {
                switch mode {
                case .encrypt:
                    result = try await sealer.encrypt(input, password: password, securityLevel: level, style: style, keyfile: keyfile, recipient: recipient)
                case .decrypt:
                    result = try await sealer.decrypt(input, password: password, keyfile: keyfile)
                    // Only now, after it opened, is the sender proven.
                    sender = sealer.sender(of: input).map { MessageSender(card: $0, contactName: contactName($0)) }
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    /// Saves the pasted block as a `.pxenc` file — the way back for a file copied as a text block,
    /// which is decrypted like any other file. No password is needed: the bytes are stored as they
    /// are, in the results folder (Downloads when results go next to the originals).
    @discardableResult
    func saveBlockAsFile() -> URL? {
        guard mode == .decrypt, !isWorking else { return nil }
        let folder = preferencesModel.preferences.outputDirectory
            ?? FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        do {
            let url = try TextArmor.saveBlock(input, into: folder, preferredName: String(localized: "Text Block") + ".pxenc")
            onBlockSaved(url)
            dismiss()
            return url
        } catch {
            clearResult()
            errorMessage = error.localizedDescription
            return nil
        }
    }

    /// Closes the sheet and forgets everything typed or decrypted — also used when the Mac locks.
    func dismiss() {
        isPresented = false
        input = ""
        password = ""
        clearResult()
    }

    private func clearResult() {
        result = nil
        sender = nil
        errorMessage = nil
    }
}
