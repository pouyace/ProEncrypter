import EncryptionCore
import Foundation
import LocalAuthentication
import Security

/// Stores file passwords as generic passwords in the user's Keychain.
///
/// Items are only readable while the device is unlocked and never sync to other devices. On the
/// iPhone they can also require Face ID / Touch ID (or the passcode) for every read: iOS then
/// asks by itself when a saved password is needed. The Mac does not use that: it needs the
/// data-protection Keychain, which an unsigned build cannot use.
struct KeychainPasswordVault: PasswordVault {
    struct Failure: LocalizedError {
        let status: OSStatus
        var errorDescription: String? {
            SecCopyErrorMessageString(status, nil) as String? ?? "Keychain error \(status)"
        }
    }

    static let defaultService = "com.proencrypter.file-passwords"
    private let service: String
    private let requiresUserPresence: Bool

    init(service: String = Self.defaultService, requiresUserPresence: Bool = false) {
        self.service = service
        self.requiresUserPresence = requiresUserPresence
    }

    func password(for identifier: String) -> String? {
        var query = baseQuery(identifier)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        if requiresUserPresence {
            let context = LAContext()
            context.localizedReason = String(localized: "Use the saved password to open the file")
            query[kSecUseAuthenticationContext as String] = context
        }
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
        if !requiresUserPresence {
            let status = SecItemUpdate(baseQuery(identifier) as CFDictionary, [kSecValueData as String: data] as CFDictionary)
            guard status == errSecItemNotFound else {
                if status != errSecSuccess { throw Failure(status: status) }
                return
            }
        } else {
            // Updating a protected item would ask for Face ID just to replace it; a fresh item does not.
            removePassword(for: identifier)
        }
        var item = try Self.newItemAttributes(requiresUserPresence: requiresUserPresence)
        item.merge(baseQuery(identifier)) { _, query in query }
        item[kSecValueData as String] = data
        let added = SecItemAdd(item as CFDictionary, nil)
        guard added == errSecSuccess else { throw Failure(status: added) }
    }

    func removePassword(for identifier: String) {
        SecItemDelete(baseQuery(identifier) as CFDictionary)
    }

    /// How a new item is protected: this device only, while unlocked, and — when asked for —
    /// only after Face ID, Touch ID or the passcode.
    static func newItemAttributes(requiresUserPresence: Bool) throws -> [String: Any] {
        var attributes: [String: Any] = [kSecAttrLabel as String: "ProEncrypter file password"]
        if requiresUserPresence {
            var error: Unmanaged<CFError>?
            guard let access = SecAccessControlCreateWithFlags(
                nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly, .userPresence, &error
            ) else {
                throw error?.takeRetainedValue() ?? Failure(status: errSecParam)
            }
            // The accessibility is part of the access control; the two keys must not be combined.
            attributes[kSecAttrAccessControl as String] = access
        } else {
            attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        }
        return attributes
    }

    private func baseQuery(_ identifier: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: identifier
        ]
    }
}
