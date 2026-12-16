import Foundation
import UniformTypeIdentifiers

/// Turns what another app shared or dropped (item providers) into private file copies.
/// Used by the Share extension and by drag and drop onto the app's window.
enum ShareItemLoader {
    static func providers(in context: NSExtensionContext?) -> [NSItemProvider] {
        let items = context?.inputItems as? [NSExtensionItem] ?? []
        return items.flatMap { $0.attachments ?? [] }
    }

    /// Copies the item's file (its richest data type, e.g. the original HEIC of a photo) into
    /// `store`, named after what the sharing app suggests.
    /// Loads every provider in turn; unreadable ones are reported by name ("Item 2" when the
    /// sending app suggests none).
    static func loadAll(_ providers: [NSItemProvider], into store: ImportedFileStore) async -> ImportedFileStore.Result {
        var result = ImportedFileStore.Result()
        for (index, provider) in providers.enumerated() {
            do {
                result.copies.append(try await load(provider, into: store))
            } catch {
                result.failures.append(provider.suggestedName ?? String(localized: "Item \(index + 1)"))
            }
        }
        return result
    }

    static func load(_ provider: NSItemProvider, into store: ImportedFileStore) async throws -> URL {
        let types = provider.registeredTypeIdentifiers.compactMap { UTType($0) }
        // A file URL is only a reference; the data types carry the content.
        guard let type = types.first(where: { $0.conforms(to: .data) || $0.conforms(to: .package) }) ?? types.first else {
            throw CocoaError(.fileReadUnknown)
        }
        let suggestedName = provider.suggestedName
        return try await withCheckedThrowingContinuation { continuation in
            // The file handed over here is deleted when the handler returns, so it is copied inside it.
            _ = provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, error in
                guard let url else {
                    continuation.resume(throwing: error ?? CocoaError(.fileReadUnknown))
                    return
                }
                do {
                    let name = ImportedFileStore.name(suggested: suggestedName, for: url)
                    continuation.resume(returning: try store.importCopy(of: url, named: name))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}
