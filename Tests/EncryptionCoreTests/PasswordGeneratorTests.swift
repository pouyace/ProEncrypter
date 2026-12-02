import XCTest
@testable import EncryptionCore

final class PasswordGeneratorTests: XCTestCase {
    func testGeneratedPasswordHasRequestedLengthAndEveryCharacterClass() {
        for _ in 0..<50 {
            let password = PasswordGenerator.generate(length: 16)
            XCTAssertEqual(password.count, 16)
            XCTAssertTrue(password.contains(where: { PasswordGenerator.lowercase.contains($0) }))
            XCTAssertTrue(password.contains(where: { PasswordGenerator.uppercase.contains($0) }))
            XCTAssertTrue(password.contains(where: { PasswordGenerator.digits.contains($0) }))
            XCTAssertTrue(password.contains(where: { PasswordGenerator.symbols.contains($0) }))
        }
    }

    func testAmbiguousCharactersAreNeverUsed() {
        let password = (0..<20).map { _ in PasswordGenerator.generate() }.joined()
        XCTAssertFalse(password.contains(where: { "0O1lI".contains($0) }))
    }

    func testLengthIsClampedToMinimum() {
        XCTAssertEqual(PasswordGenerator.generate(length: 2).count, PasswordGenerator.minimumLength)
    }

    func testGeneratedPasswordsAreUniqueAndStrong() {
        let first = PasswordGenerator.generate()
        let second = PasswordGenerator.generate()
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(PasswordStrength.evaluate(first), .strong)
    }

    func testSecurityLevelsAreOrderedAndWithinFormatLimits() {
        let iterations = SecurityLevel.allCases.map(\.iterations)
        XCTAssertEqual(iterations, iterations.sorted())
        XCTAssertTrue(iterations.allSatisfy { $0 <= KeyDerivationParameters.maximumIterations })
        XCTAssertEqual(SecurityLevel.standard.iterations, KeyDerivationParameters.defaultIterations)
    }
}
