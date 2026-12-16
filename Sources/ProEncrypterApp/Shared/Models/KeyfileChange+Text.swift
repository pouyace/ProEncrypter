import EncryptionCore
import Foundation

/// How the keyfile choices of the Change Password sheet read, on the Mac and the iPhone.
extension KeyfileChange {
    var title: String {
        switch self {
        case .keep: String(localized: "Keep as it is")
        case .add: String(localized: "Add the chosen keyfile")
        case .remove: String(localized: "Remove the keyfile")
        }
    }

    var explanation: String? {
        switch self {
        case .keep: nil
        case .add: String(localized: "Afterwards these files open only with the password and the keyfile.")
        case .remove: String(localized: "Afterwards the password alone opens these files.")
        }
    }
}
