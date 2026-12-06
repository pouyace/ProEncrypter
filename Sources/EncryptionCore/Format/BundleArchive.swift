import Foundation

/// A minimal archive that packs several files into one plaintext stream, which is then
/// encrypted like any other file. It never exists unencrypted on disk.
///
/// ```
/// "PXBNDL" | version (1 or 2) | entry count (UInt32)
/// repeated: name length (UInt16) | UTF-8 name | size (UInt64) | file bytes
/// ```
///
/// In version 1 a name is a plain file name. Version 2 allows a relative path ("Day 1/beach.jpg")
/// so folders come back as they were; it is written only when some entry is in a subfolder, so
/// flat archives still open in builds that know version 1 only.
public enum BundleArchive {
    /// Extension of the (encrypted) bundle's inner name, e.g. `Photos.pxbundle`.
    public static let fileExtension = "pxbundle"

    static let magic = Data("PXBNDL".utf8)
    static let flatVersion: UInt8 = 1
    static let nestedVersion: UInt8 = 2
    static let maximumEntryCount: UInt32 = 100_000
    static let maximumNameLength: UInt16 = 1_024

    static func isBundleName(_ fileName: String) -> Bool {
        (fileName as NSString).pathExtension.lowercased() == fileExtension
    }

    /// Each file's path inside the archive: relative to the deepest folder that contains them all,
    /// so one dropped folder keeps its inner structure and loose files stay flat.
    public static func entryPaths(for files: [URL]) -> [String] {
        let folders = files.map { $0.standardizedFileURL.deletingLastPathComponent().pathComponents }
        guard var common = folders.first else { return [] }
        for components in folders.dropFirst() {
            common = Array(zip(common, components).prefix { $0 == $1 }.map(\.0))
        }
        return files.map { Array($0.standardizedFileURL.pathComponents.dropFirst(common.count)).joined(separator: "/") }
    }

    /// The path components of a version 2 entry, each checked like a file name, so no entry can
    /// point outside the extraction folder ("..", absolute paths, empty components).
    static func safeComponents(of path: String) throws -> [String] {
        let components = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard !components.isEmpty else { throw EncryptionError.invalidFileName }
        return try components.map(FileNameSanitizer.sanitize)
    }

    static func headerBytes(entryCount: Int, version: UInt8) -> Data {
        var writer = BinaryWriter()
        writer.write(magic)
        writer.write(version)
        writer.write(UInt32(entryCount))
        return writer.data
    }

    static func entryHeaderBytes(name: String, size: UInt64) -> Data {
        let nameBytes = Data(name.utf8)
        var writer = BinaryWriter()
        writer.write(UInt16(nameBytes.count))
        writer.write(nameBytes)
        writer.write(size)
        return writer.data
    }
}

// MARK: - Packing

/// Produces the bundle byte stream from a list of files, reading each one lazily.
final class BundleByteSource: ByteSource {
    private enum Segment {
        case bytes(Data)
        case file(URL, size: UInt64)
    }

    let totalByteCount: UInt64
    private var segments: [Segment]
    private var currentData = Data()
    private var currentHandle: FileHandle?
    private var currentRemaining: UInt64 = 0

    init(files: [URL]) throws {
        guard !files.isEmpty, files.count <= Int(BundleArchive.maximumEntryCount) else {
            throw CocoaError(.fileReadUnknown)
        }
        let paths = BundleArchive.entryPaths(for: files)
        let version = paths.contains { $0.contains("/") } ? BundleArchive.nestedVersion : BundleArchive.flatVersion
        let header = BundleArchive.headerBytes(entryCount: files.count, version: version)
        var segments: [Segment] = [.bytes(header)]
        var total = UInt64(header.count)
        for (url, path) in zip(files, paths) {
            let size = try FileByteSource(url: url).totalByteCount
            let entryHeader = BundleArchive.entryHeaderBytes(name: path, size: size)
            segments.append(.bytes(entryHeader))
            segments.append(.file(url, size: size))
            total += UInt64(entryHeader.count) + size
        }
        self.segments = segments.reversed()  // pop from the end
        self.totalByteCount = total
    }

    func read(upTo count: Int) throws -> Data {
        while true {
            if !currentData.isEmpty {
                let piece = currentData.prefix(count)
                currentData.removeFirst(piece.count)
                return Data(piece)
            }
            if let handle = currentHandle, currentRemaining > 0 {
                let wanted = Int(min(UInt64(count), currentRemaining))
                let piece = try handle.read(upToCount: wanted) ?? Data()
                // A file that shrank after we measured it would corrupt the archive layout.
                guard !piece.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
                currentRemaining -= UInt64(piece.count)
                return piece
            }
            try? currentHandle?.close()
            currentHandle = nil

            guard let next = segments.popLast() else { return Data() }
            switch next {
            case .bytes(let data):
                currentData = data
            case .file(let url, let size):
                currentHandle = try FileHandle(forReadingFrom: url)
                currentRemaining = size
            }
        }
    }

    func close() {
        try? currentHandle?.close()
        currentHandle = nil
    }
}

// MARK: - Unpacking

/// One file inside an archive, as listed without extracting anything.
public struct ArchiveEntry: Equatable, Sendable {
    /// Relative path with "/" separators; a plain name in flat (version 1) archives.
    public let path: String
    public let byteCount: UInt64

    public init(path: String, byteCount: UInt64) {
        self.path = path
        self.byteCount = byteCount
    }

    /// `true` if `selection` names this entry or a folder above it ("Day 1" selects "Day 1/a.jpg").
    public func isSelected(by selection: Set<String>) -> Bool {
        var prefix = ""
        for component in path.split(separator: "/") {
            let part = String(component)
            prefix = prefix.isEmpty ? part : prefix + "/" + part
            if selection.contains(prefix) { return true }
        }
        return false
    }
}

/// Receives the entries a `BundleParser` finds, in order: begin, zero or more writes, end.
protocol BundleEntrySink: AnyObject {
    /// `components` are already sanitised; the last one is the file name.
    func beginEntry(components: [String], byteCount: UInt64) throws
    func write(_ data: Data) throws
    func endEntry() throws
    /// The stream broke off; release whatever is open.
    func abandon()
}

/// Incrementally parses a bundle stream fed with decrypted chunks, so the bundle never needs to
/// be stored as one file. What happens to each entry is up to the sink: extract or just list.
final class BundleParser {
    private enum State {
        case header
        case entryNameLength
        case entryName(length: Int)
        case entrySize(components: [String])
        case entryBody(remaining: UInt64)
        case finished
    }

    private let sink: BundleEntrySink
    private var state = State.header
    private var buffer = Data()
    private var entriesLeft: UInt32 = 0
    private var version = BundleArchive.flatVersion

    init(sink: BundleEntrySink) {
        self.sink = sink
    }

    func consume(_ data: Data) throws {
        buffer.append(data)
        while try step() {}
    }

    /// Must be called after the last chunk; fails if the stream ended mid-archive.
    func finish() throws {
        guard case .finished = state, buffer.isEmpty else {
            sink.abandon()
            throw EncryptionError.corruptedFile
        }
    }

    /// Advances the state machine once. Returns `false` when more input is needed.
    private func step() throws -> Bool {
        switch state {
        case .header:
            let length = BundleArchive.magic.count + 1 + 4
            guard var reader = take(length) else { return false }
            guard try reader.readBytes(BundleArchive.magic.count) == BundleArchive.magic else {
                throw EncryptionError.corruptedFile
            }
            version = try reader.read(UInt8.self)
            guard version == BundleArchive.flatVersion || version == BundleArchive.nestedVersion else {
                throw EncryptionError.corruptedFile
            }
            entriesLeft = try reader.read(UInt32.self)
            guard entriesLeft <= BundleArchive.maximumEntryCount else { throw EncryptionError.corruptedFile }
            state = entriesLeft == 0 ? .finished : .entryNameLength

        case .entryNameLength:
            guard var reader = take(2) else { return false }
            let length = try reader.read(UInt16.self)
            guard length > 0, length <= BundleArchive.maximumNameLength else { throw EncryptionError.corruptedFile }
            state = .entryName(length: Int(length))

        case .entryName(let length):
            guard var reader = take(length) else { return false }
            guard let name = String(data: try reader.readBytes(length), encoding: .utf8) else {
                throw EncryptionError.corruptedFile
            }
            // Version 1 keeps only the file name; version 2 keeps checked subfolders.
            let components = version == BundleArchive.nestedVersion
                ? try BundleArchive.safeComponents(of: name)
                : [try FileNameSanitizer.sanitize(name)]
            state = .entrySize(components: components)

        case .entrySize(let components):
            guard var reader = take(8) else { return false }
            let size = try reader.read(UInt64.self)
            try sink.beginEntry(components: components, byteCount: size)
            state = .entryBody(remaining: size)

        case .entryBody(let remaining):
            if remaining == 0 {
                try sink.endEntry()
                entriesLeft -= 1
                state = entriesLeft == 0 ? .finished : .entryNameLength
                return true
            }
            guard !buffer.isEmpty else { return false }
            let count = Int(min(UInt64(buffer.count), remaining))
            try sink.write(Data(buffer.prefix(count)))
            buffer.removeFirst(count)
            state = .entryBody(remaining: remaining - UInt64(count))

        case .finished:
            // Trailing bytes after the last entry mean the archive was tampered with.
            if !buffer.isEmpty { throw EncryptionError.corruptedFile }
            return false
        }
        return true
    }

    /// Removes and returns `count` bytes from the buffer, or `nil` if not enough are available yet.
    private func take(_ count: Int) -> BinaryReader? {
        guard buffer.count >= count else { return nil }
        let bytes = buffer.prefix(count)
        buffer.removeFirst(count)
        return BinaryReader(Data(bytes))
    }
}

/// Writes entries into `directory`, recreating subfolders. With a `selection`, only the chosen
/// entries (or folders) are written; the rest are read past, still authenticated.
final class BundleExtractor: BundleEntrySink {
    private let directory: URL
    private let selection: Set<String>?
    private let fileManager: FileManager
    private var handle: FileHandle?
    private(set) var extractedCount = 0

    init(directory: URL, selection: Set<String>? = nil, fileManager: FileManager = .default) {
        self.directory = directory
        self.selection = selection
        self.fileManager = fileManager
    }

    func beginEntry(components: [String], byteCount: UInt64) throws {
        if let selection {
            let entry = ArchiveEntry(path: components.joined(separator: "/"), byteCount: byteCount)
            guard entry.isSelected(by: selection) else { return }
        }
        var folders = components
        let name = folders.removeLast()
        let folder = folders.reduce(directory) { $0.appendingPathComponent($1, isDirectory: true) }
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = UniqueFileNamer.availableURL(in: folder, preferredName: name, fileManager: fileManager)
        guard fileManager.createFile(atPath: url.path, contents: nil) else {
            throw CocoaError(.fileWriteNoPermission, userInfo: [NSFilePathErrorKey: url.path])
        }
        handle = try FileHandle(forWritingTo: url)
        extractedCount += 1
    }

    func write(_ data: Data) throws {
        try handle?.write(contentsOf: data)
    }

    func endEntry() throws {
        try handle?.close()
        handle = nil
    }

    func abandon() {
        try? handle?.close()
        handle = nil
    }
}

/// Collects the entries' paths and sizes and discards their bytes.
final class BundleLister: BundleEntrySink {
    private(set) var entries: [ArchiveEntry] = []

    func beginEntry(components: [String], byteCount: UInt64) throws {
        entries.append(ArchiveEntry(path: components.joined(separator: "/"), byteCount: byteCount))
    }

    func write(_ data: Data) throws {}
    func endEntry() throws {}
    func abandon() {}
}

/// Passes on the bytes of one entry, found by its exact path, and skips every other one.
/// Only the first entry with that path is used; `maximumByteCount` is checked before any byte.
final class BundleEntryReader: BundleEntrySink {
    private let path: String
    private let maximumByteCount: UInt64?
    private let output: (Data) throws -> Void
    private var isReading = false
    /// The entry that was read, once it was found.
    private(set) var found: ArchiveEntry?

    init(path: String, maximumByteCount: UInt64? = nil, output: @escaping (Data) throws -> Void) {
        self.path = path
        self.maximumByteCount = maximumByteCount
        self.output = output
    }

    func beginEntry(components: [String], byteCount: UInt64) throws {
        let entryPath = components.joined(separator: "/")
        guard found == nil, entryPath == path else { return }
        if let maximumByteCount, byteCount > maximumByteCount {
            throw EncryptionError.tooLargeForPreview(limit: maximumByteCount)
        }
        found = ArchiveEntry(path: entryPath, byteCount: byteCount)
        isReading = true
    }

    func write(_ data: Data) throws {
        if isReading { try output(data) }
    }

    func endEntry() throws {
        isReading = false
    }

    func abandon() {
        isReading = false
    }
}

