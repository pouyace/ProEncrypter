import EncryptionCore
import Foundation
import Security

/// Stores file passwords as generic passwords in the user's login Keychain.
///
/// Items are only readable while the Mac is unlocked and never sync to other devices.
struct KeychainPasswordVault: PasswordVault {
    struct Failure: LocalizedError {
        let status: OSStatus
        var errorDescription: String? {
            SecCopyErrorMessageString(status, nil) as String? ?? "Keychain error \(status)"
        }
    }

    static let defaultService = "com.proencrypter.file-passwords"
    private let service: String

    init(service: String = Self.defaultService) {
        self.service = service
    }

    func password(for identifier: String) -> String? {
        var query = baseQuery(identifier)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func containsPassword(for identifier: String) -> Bool {
        // Asking for attributes only never touches the secret, so this cannot show a prompt.
        var query = baseQuery(identifier)
        query[kSecReturnAttributes as String] = true
        return SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess
    }

    func save(_ password: String, for identifier: String) throws {
        let data = Data(password.utf8)
        let status = SecItemUpdate(baseQuery(identifier) as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        switch status {
        case errSecSuccess:
            return
        case errSecItemNotFound:
            var item = baseQuery(identifier)
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            item[kSecAttrLabel as String] = "ProEncrypter file password"
            let added = SecItemAdd(item as CFDictionary, nil)
            guard added == errSecSuccess else { throw Failure(status: added) }
        default:
            throw Failure(status: status)
        }
    }

    func removePassword(for identifier: String) {
        SecItemDelete(baseQuery(identifier) as CFDictionary)
    }

    private func baseQuery(_ identifier: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: identifier
        ]
    }
}
