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

/// Incrementally parses a bundle stream and writes each entry into `directory`.
/// Fed with decrypted chunks, so the bundle never needs to be stored as one file.
final class BundleExtractor {
    private enum State {
        case header
        case entryNameLength
        case entryName(length: Int)
        /// `folder` is where the entry goes: the extraction folder or a subfolder of it.
        case entrySize(folder: URL, name: String)
        case entryBody(handle: FileHandle, remaining: UInt64)
        case finished
    }

    private let directory: URL
    private let fileManager: FileManager
    private var state = State.header
    private var buffer = Data()
    private var entriesLeft: UInt32 = 0
    private var version = BundleArchive.flatVersion

    init(directory: URL, fileManager: FileManager = .default) {
        self.directory = directory
        self.fileManager = fileManager
    }

    func consume(_ data: Data) throws {
        buffer.append(data)
        while try step() {}
    }

    /// Must be called after the last chunk; fails if the stream ended mid-archive.
    func finish() throws {
        guard case .finished = state, buffer.isEmpty else {
            closeOpenEntry()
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
            state = try destination(for: name)

        case .entrySize(let folder, let name):
            guard var reader = take(8) else { return false }
            let size = try reader.read(UInt64.self)
            let url = UniqueFileNamer.availableURL(in: folder, preferredName: name, fileManager: fileManager)
            guard fileManager.createFile(atPath: url.path, contents: nil) else {
                throw CocoaError(.fileWriteNoPermission, userInfo: [NSFilePathErrorKey: url.path])
            }
            state = .entryBody(handle: try FileHandle(forWritingTo: url), remaining: size)

        case .entryBody(let handle, let remaining):
            if remaining == 0 {
                try handle.close()
                entriesLeft -= 1
                state = entriesLeft == 0 ? .finished : .entryNameLength
                return true
            }
            guard !buffer.isEmpty else { return false }
            let count = Int(min(UInt64(buffer.count), remaining))
            try handle.write(contentsOf: buffer.prefix(count))
            buffer.removeFirst(count)
            state = .entryBody(handle: handle, remaining: remaining - UInt64(count))

        case .finished:
            // Trailing bytes after the last entry mean the archive was tampered with.
            if !buffer.isEmpty { throw EncryptionError.corruptedFile }
            return false
        }
        return true
    }

    /// Version 1 keeps only the file name; version 2 recreates the entry's subfolders first.
    private func destination(for name: String) throws -> State {
        guard version == BundleArchive.nestedVersion else {
            return .entrySize(folder: directory, name: try FileNameSanitizer.sanitize(name))
        }
        var components = try BundleArchive.safeComponents(of: name)
        let fileName = components.removeLast()
        let folder = components.reduce(directory) { $0.appendingPathComponent($1, isDirectory: true) }
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        return .entrySize(folder: folder, name: fileName)
    }

    /// Removes and returns `count` bytes from the buffer, or `nil` if not enough are available yet.
    private func take(_ count: Int) -> BinaryReader? {
        guard buffer.count >= count else { return nil }
        let bytes = buffer.prefix(count)
        buffer.removeFirst(count)
        return BinaryReader(Data(bytes))
    }

    private func closeOpenEntry() {
        if case .entryBody(let handle, _) = state { try? handle.close() }
    }
}
