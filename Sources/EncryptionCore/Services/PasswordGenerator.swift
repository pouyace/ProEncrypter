import Foundation

/// Generates random passwords that are strong yet easy to read back.
public enum PasswordGenerator {
    /// Look-alike characters (0/O, 1/l/I) are left out so a password can be copied by hand.
    static let lowercase = Array("abcdefghijkmnopqrstuvwxyz")
    static let uppercase = Array("ABCDEFGHJKLMNPQRSTUVWXYZ")
    static let digits = Array("23456789")
    static let symbols = Array("-_.!@#$%*+=?")

    public static let defaultLength = 20
    public static let minimumLength = 8

    /// A password containing at least one character from every class.
    public static func generate(length: Int = defaultLength) -> String {
        var generator = SystemRandomNumberGenerator()
        return generate(length: length, using: &generator)
    }

    static func generate<R: RandomNumberGenerator>(length: Int, using generator: inout R) -> String {
        let length = max(length, minimumLength)
        let classes = [lowercase, uppercase, digits, symbols]
        let allCharacters = classes.flatMap { $0 }

        // One guaranteed pick per class, the rest from the full pool, then shuffle positions.
        var characters = classes.map { $0.randomElement(using: &generator)! }
        while characters.count < length {
            characters.append(allCharacters.randomElement(using: &generator)!)
        }
        characters.shuffle(using: &generator)
        return String(characters)
    }
}
