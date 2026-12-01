import Foundation

/// Expands a user selection (files and folders) into the list of regular files to process.
public enum FileCollector {
    /// Returns every regular file in `urls`, descending into folders recursively.
    ///
    /// Hidden files (e.g. `.DS_Store`) and the contents of bundles/packages are skipped,
    /// duplicates are removed, and the original order is preserved.
    public static func collectFiles(from urls: [URL], fileManager: FileManager = .default) -> [URL] {
        var seen = Set<URL>()
        var result: [URL] = []

        func append(_ url: URL) {
            let standardized = url.standardizedFileURL
            if seen.insert(standardized).inserted { result.append(standardized) }
        }

        for url in urls {
            switch kind(of: url) {
            case .regularFile:
                append(url)
            case .directory:
                filesInside(directory: url, fileManager: fileManager).forEach(append)
            case .other:
                continue
            }
        }
        return result
    }

    private enum ItemKind { case regularFile, directory, other }

    private static func kind(of url: URL) -> ItemKind {
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey, .isPackageKey]) else {
            return .other
        }
        if values.isRegularFile == true { return .regularFile }
        // Packages (e.g. .app bundles) look like folders but are treated as opaque; skip them.
        if values.isDirectory == true, values.isPackage != true { return .directory }
        return .other
    }

    private static func filesInside(directory: URL, fileManager: FileManager) -> [URL] {
        guard let enumerator = fileManager.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }

        let files = enumerator.compactMap { $0 as? URL }.filter { kind(of: $0) == .regularFile }
        return files.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }
}
