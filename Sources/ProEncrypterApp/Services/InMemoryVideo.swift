import AVFoundation
import UniformTypeIdentifiers

/// Plays a decrypted video straight from memory, with no temporary file.
///
/// The asset gets a made-up `pxenc-memory:` URL that AVFoundation cannot load by itself, so it
/// asks this resource-loader delegate for the content type, the length and then byte ranges,
/// which are answered from `data`.
final class InMemoryVideo: NSObject, AVAssetResourceLoaderDelegate, @unchecked Sendable {
    static let scheme = "pxenc-memory"

    let asset: AVURLAsset
    private let data: Data
    private let contentType: UTType
    private let queue = DispatchQueue(label: "ProEncrypter.InMemoryVideo")

    /// `nil` unless the extension names a movie type; whether it really plays is known only
    /// once AVFoundation has looked at the bytes (`asset.load(.isPlayable)`).
    init?(data: Data, fileExtension: String) {
        guard let type = UTType(filenameExtension: fileExtension), type.conforms(to: .movie) else { return nil }
        var components = URLComponents()
        components.scheme = Self.scheme
        components.host = "video"
        components.path = "/clip." + fileExtension.lowercased()
        guard let url = components.url else { return nil }
        self.data = data
        self.contentType = type
        self.asset = AVURLAsset(url: url)
        super.init()
        // The loader keeps only a weak reference; the asset's owner keeps this object alive.
        asset.resourceLoader.setDelegate(self, queue: queue)
    }

    func resourceLoader(
        _ resourceLoader: AVAssetResourceLoader,
        shouldWaitForLoadingOfRequestedResource loadingRequest: AVAssetResourceLoadingRequest
    ) -> Bool {
        if let info = loadingRequest.contentInformationRequest {
            info.contentType = contentType.identifier
            info.contentLength = Int64(data.count)
            info.isByteRangeAccessSupported = true
        }
        if let request = loadingRequest.dataRequest {
            guard let range = Self.byteRange(
                offset: request.requestedOffset,
                length: request.requestedLength,
                toEnd: request.requestsAllDataToEndOfResource,
                total: data.count
            ) else {
                loadingRequest.finishLoading(with: CocoaError(.fileReadCorruptFile))
                return true
            }
            // Answered in slices so a request "to the end" never copies the whole film at once.
            for slice in Self.slices(of: range, size: Self.sliceSize) {
                request.respond(with: data.subdata(in: slice))
            }
        }
        loadingRequest.finishLoading()
        return true
    }

    static let sliceSize = 1 << 20

    /// The bytes a data request asks for, clamped to the video; `nil` for an impossible offset.
    static func byteRange(offset: Int64, length: Int, toEnd: Bool, total: Int) -> Range<Int>? {
        guard offset >= 0, offset <= Int64(total), length >= 0 else { return nil }
        let start = Int(offset)
        let end = toEnd ? total : min(total, start + length)
        return start..<end
    }

    static func slices(of range: Range<Int>, size: Int) -> [Range<Int>] {
        stride(from: range.lowerBound, to: range.upperBound, by: size).map {
            $0..<min($0 + size, range.upperBound)
        }
    }
}
