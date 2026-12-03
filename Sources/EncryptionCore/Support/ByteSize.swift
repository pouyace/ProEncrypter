import Foundation

/// Human-readable file sizes ("1.5 MB", "۱٫۵ مگابایت") in the user's interface locale.
///
/// One entry point for the app and the core's error messages, so every size uses the same
/// style and the locale's own digits — a Persian interface shows Persian digits.
public enum ByteSize {
    public static func format(_ byteCount: Int64, locale: Locale = .autoupdatingCurrent) -> String {
        byteCount.formatted(.byteCount(style: .file).locale(locale))
    }

    public static func format(_ byteCount: Int, locale: Locale = .autoupdatingCurrent) -> String {
        format(Int64(byteCount), locale: locale)
    }
}
