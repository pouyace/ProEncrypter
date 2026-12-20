import Foundation

/// Saves contacts in `UserDefaults`. Public keys are not secret, so the Keychain is not needed;
/// what matters is that they are not changed, which the fingerprint check covers.
struct ContactStore {
    static let key = "contacts"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> [Contact] {
        guard let data = defaults.data(forKey: Self.key) else { return [] }
        return (try? JSONDecoder().decode([Contact].self, from: data)) ?? []
    }

    func save(_ contacts: [Contact]) {
        defaults.set(try? JSONEncoder().encode(contacts), forKey: Self.key)
    }
}
