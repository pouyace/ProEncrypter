import Foundation

/// Writes output to a hidden temporary file next to the destination and moves it
/// into place only on success, so a failed or cancelled run never leaves a
/// half-written file behind.
enum AtomicFileWriter {
    static func write(
        toDirectory directory: URL,
        preferredName: String,
        fileManager: FileManager = .default,
        body: (FileHandle) throws -> Void
    ) throws -> URL {
        let temporaryURL = directory.appendingPathComponent(".\(UUID().uuidString).partial")
        guard fileManager.createFile(atPath: temporaryURL.path, contents: nil) else {
            throw CocoaError(.fileWriteNoPermission, userInfo: [NSFilePathErrorKey: directory.path])
        }
        do {
            let handle = try FileHandle(forWritingTo: temporaryURL)
            do {
                try body(handle)
                try handle.close()
            } catch {
                try? handle.close()
                throw error
            }
            let destination = UniqueFileNamer.availableURL(in: directory, preferredName: preferredName, fileManager: fileManager)
            try fileManager.moveItem(at: temporaryURL, to: destination)
            return destination
        } catch {
            try? fileManager.removeItem(at: temporaryURL)
            throw error
        }
    }
}

/// The folder counterpart of `AtomicFileWriter`: fills a hidden staging folder and renames it
/// into place only when `body` succeeds.
enum AtomicDirectoryWriter {
    static func write(
        toDirectory directory: URL,
        preferredName: String,
        fileManager: FileManager = .default,
        body: (URL) throws -> Void
    ) throws -> URL {
        let staging = directory.appendingPathComponent(".\(UUID().uuidString).partial", isDirectory: true)
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: false)
        do {
            try body(staging)
            let destination = UniqueFileNamer.availableURL(in: directory, preferredName: preferredName, fileManager: fileManager)
            try fileManager.moveItem(at: staging, to: destination)
            return destination
        } catch {
            try? fileManager.removeItem(at: staging)
            throw error
        }
    }
}

/// Finds a name that does not collide with an existing file: `photo.jpg`, `photo 2.jpg`, `photo 3.jpg`…
public enum UniqueFileNamer {
    public static func availableURL(in directory: URL, preferredName: String, fileManager: FileManager = .default) -> URL {
        let candidate = directory.appendingPathComponent(preferredName)
        guard fileManager.fileExists(atPath: candidate.path) else { return candidate }

        let base = (preferredName as NSString).deletingPathExtension
        let ext = (preferredName as NSString).pathExtension
        var counter = 2
        while true {
            let name = ext.isEmpty ? "\(base) \(counter)" : "\(base) \(counter).\(ext)"
            let url = directory.appendingPathComponent(name)
            if !fileManager.fileExists(atPath: url.path) { return url }
            counter += 1
        }
    }
}
