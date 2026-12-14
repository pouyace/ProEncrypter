#if canImport(AppKit)
import AppKit

/// The image type previews hold: `NSImage` on the Mac, `UIImage` on iPhone and iPad.
typealias PlatformImage = NSImage
#elseif canImport(UIKit)
import UIKit

typealias PlatformImage = UIImage
#endif
