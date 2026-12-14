import EncryptionCore
import Foundation

/// The keyfile chosen for this session: where it is (to show its name) and its digest.
struct SelectedKeyfile: Equatable {
    let url: URL
    let keyfile: Keyfile

    var name: String { url.lastPathComponent }
}
