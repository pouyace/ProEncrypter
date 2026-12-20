import EncryptionCore
import Foundation

/// Someone files can be encrypted for: a name the user chose and their public key.
struct Contact: Identifiable, Equatable, Codable {
    let id: UUID
    var name: String
    /// The `pxkey1:` line; kept as text so the stored form is the one people exchange.
    let keyText: String

    var card: PublicKeyCard? { try? PublicKeyCard(text: keyText) }
    var fingerprint: String { card?.fingerprint ?? "" }
}
