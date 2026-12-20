import Foundation

/// Decides whether a filename looks like a macOS screenshot or screen recording.
///
/// macOS names captures "<prefix> <date> at <time>.<ext>", where the prefix and the
/// word between date and time are localized ("Bildschirmfoto … um …",
/// "Capture d’écran … à …"). The date and time keep the same shape in every
/// language, so localized names are matched by that shape.
enum ScreenshotMatcher {
    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff", "tif", "gif", "pdf", "bmp", "psd"]
    static let videoExtensions: Set<String> = ["mov", "mp4"]

    private static let englishScreenshot = regex(#"^(Screenshot|Screen Shot) .+ at .+$"#)
    private static let englishRecording = regex(#"^Screen Recording .+ at .+$"#)

    /// "2026-12-20 at 10.30.12", optionally followed by an AM/PM marker and a
    /// duplicate counter such as " 2" or " (2)". The time separator is "." in
    /// every locale, because ":" is not allowed in Finder filenames.
    private static let localizedDateTime = regex(
        #"\d{4}-\d{2}-\d{2}\D{1,14}\d{1,2}\.\d{2}\.\d{2}(\s?\p{L}{1,4}\.?){0,2}(\s\(?\d{1,3}\)?)?$"#)

    static func classify(filename: String) -> ItemKind? {
        guard !filename.hasPrefix(".") else { return nil }
        let name = filename as NSString
        let ext = name.pathExtension.lowercased()
        let stem = name.deletingPathExtension
        guard !stem.isEmpty else { return nil }

        let isImage = imageExtensions.contains(ext)
        let isVideo = videoExtensions.contains(ext)
        guard isImage || isVideo else { return nil }

        if isVideo, matches(englishRecording, stem) { return .recording }
        if isImage, matches(englishScreenshot, stem) { return .screenshot }
        if matches(localizedDateTime, stem) { return isVideo ? .recording : .screenshot }
        return nil
    }

    private static func regex(_ pattern: String) -> NSRegularExpression {
        // The patterns are compile-time constants, so a failure here is a programming error.
        // swiftlint:disable:next force_try
        try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }

    private static func matches(_ regex: NSRegularExpression, _ string: String) -> Bool {
        let range = NSRange(string.startIndex..., in: string)
        return regex.firstMatch(in: string, options: [], range: range) != nil
    }
}
