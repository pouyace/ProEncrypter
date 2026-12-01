import Foundation
import Security

/// Cryptographically secure random bytes backed by the system CSPRNG.
enum SecureRandom {
    static func bytes(count: Int) -> Data {
        var data = Data(count: count)
        let status = data.withUnsafeMutableBytes { buffer -> OSStatus in
            guard let base = buffer.baseAddress else { return errSecSuccess }
            return SecRandomCopyBytes(kSecRandomDefault, count, base)
        }
        precondition(status == errSecSuccess, "System CSPRNG failed (\(status))")
        return data
    }
}
