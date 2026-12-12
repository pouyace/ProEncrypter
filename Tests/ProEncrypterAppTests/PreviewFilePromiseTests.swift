import AppKit
import UniformTypeIdentifiers
import XCTest
@testable import ProEncrypterApp

final class PreviewFilePromiseTests: XCTestCase {
    func testPromiseNamesTheFileAndWritesItsBytesWhereTheReceiverAsks() throws {
        let promise = PreviewFilePromise(fileName: "photo.jpg", data: Data([1, 2, 3]))
        let provider = promise.makeProvider()
        XCTAssertEqual(promise.fileType, UTType.jpeg.identifier)
        XCTAssertEqual(promise.filePromiseProvider(provider, fileNameForType: promise.fileType), "photo.jpg")

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Promise-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let target = folder.appendingPathComponent("photo.jpg")

        var reported: Error?? = .none
        promise.filePromiseProvider(provider, writePromiseTo: target) { reported = .some($0) }

        XCTAssertNotNil(reported, "The receiver is always told the outcome")
        XCTAssertNil(reported ?? nil)
        XCTAssertEqual(try Data(contentsOf: target), Data([1, 2, 3]))
    }

    func testUnknownExtensionsArePlainData() {
        XCTAssertEqual(PreviewFilePromise(fileName: "notes", data: Data()).fileType, UTType.data.identifier)
    }

    func testAFailedWriteIsReported() {
        let promise = PreviewFilePromise(fileName: "a.txt", data: Data("a".utf8))
        var reported: Error?
        promise.filePromiseProvider(promise.makeProvider(), writePromiseTo: URL(fileURLWithPath: "/nonexistent-\(UUID().uuidString)/a.txt")) {
            reported = $0
        }
        XCTAssertNotNil(reported)
    }
}
