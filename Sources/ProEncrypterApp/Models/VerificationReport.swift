import EncryptionCore
import Foundation

/// What "Verify Integrity" found: the file opens with the password and is undamaged.
struct VerificationReport: Identifiable, Equatable {
    let id = UUID()
    /// The encrypted file as it appears in the list.
    let fileName: String
    /// What is inside, from the authenticated metadata.
    let contents: VerifiedFileInfo

    var title: String { String(localized: "The file is intact") }

    var message: String {
        // The name is appended, not interpolated, so it carries no invisible bidi marks.
        String(localized: "It opens with the password and every byte is authentic. It contains:")
            + "\n" + contents.originalFileName
            + " (" + ByteSize.format(Int64(clamping: contents.originalByteCount)) + ")"
    }
}
