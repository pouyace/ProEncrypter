import Darwin
import Foundation

/// Asks at the terminal without echoing, like `sudo`. Fails when there is no terminal.
public struct TerminalPasswordReader: PasswordReading {
    public init() {}

    public func readPassword(prompt: String) -> String? {
        var buffer = [CChar](repeating: 0, count: 1024)
        defer { _ = memset_s(&buffer, buffer.count, 0, buffer.count) }
        return buffer.withUnsafeMutableBufferPointer { storage in
            readpassphrase(prompt, storage.baseAddress, storage.count, RPP_REQUIRE_TTY).map { String(cString: $0) }
        }
    }
}

/// Reads one line from standard input, for `echo "$PASSWORD" | pxenc decrypt --password-stdin`.
public struct StandardInputPasswordReader: PasswordReading {
    public init() {}

    public func readPassword(prompt: String) -> String? {
        readLine(strippingNewline: true)
    }
}
