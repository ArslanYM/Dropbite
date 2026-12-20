import XCTest
@testable import Dropbite

/// Tests for recognizing screenshot and screen recording filenames.
final class ScreenshotMatcherTests: XCTestCase {
    func testEnglishScreenshots() {
        XCTAssertEqual(ScreenshotMatcher.classify(filename: "Screenshot 2026-12-20 at 10.30.12.png"), .screenshot)
        XCTAssertEqual(ScreenshotMatcher.classify(filename: "Screenshot 2026-12-20 at 10.30.12 AM.png"), .screenshot)
        // Recent macOS versions put a narrow no-break space before AM/PM.
        XCTAssertEqual(ScreenshotMatcher.classify(filename: "Screenshot 2026-12-20 at 10.30.12\u{202F}PM.png"), .screenshot)
        XCTAssertEqual(ScreenshotMatcher.classify(filename: "Screen Shot 2019-03-01 at 9.05.44 PM.png"), .screenshot)
    }

    func testDuplicateCountersAndOtherFormats() {
        XCTAssertEqual(ScreenshotMatcher.classify(filename: "Screenshot 2026-12-20 at 10.30.12 2.png"), .screenshot)
        XCTAssertEqual(ScreenshotMatcher.classify(filename: "Screenshot 2026-12-20 at 10.30.12 (2).png"), .screenshot)
        XCTAssertEqual(ScreenshotMatcher.classify(filename: "Screenshot 2026-12-20 at 10.30.12.jpg"), .screenshot)
        XCTAssertEqual(ScreenshotMatcher.classify(filename: "Screenshot 2026-12-20 at 10.30.12.HEIC"), .screenshot)
        XCTAssertEqual(ScreenshotMatcher.classify(filename: "Screenshot 2026-12-20 at 10.30.12.pdf"), .screenshot)
    }

    func testEnglishRecordings() {
        XCTAssertEqual(ScreenshotMatcher.classify(filename: "Screen Recording 2026-12-20 at 10.30.12.mov"), .recording)
        XCTAssertEqual(ScreenshotMatcher.classify(filename: "Screen Recording 2026-12-20 at 4.01.09 PM.mov"), .recording)
        XCTAssertEqual(ScreenshotMatcher.classify(filename: "Screen Recording 2026-12-20 at 10.30.12.mp4"), .recording)
    }

    func testLocalizedNamesMatchByDateFormat() {
        let screenshots = [
            "Bildschirmfoto 2026-12-20 um 10.30.12.png",
            "Capture d’écran 2026-12-20 à 10.30.12.png",
            "Captura de pantalla 2026-12-20 a las 10.30.12.png",
            "Captura de pantalla 2026-12-20 a la(s) 10.30.12 p. m..png",
            "Schermata 2026-12-20 alle 10.30.12.png",
            "スクリーンショット 2026-12-20 10.30.12.png",
            "截屏2026-12-20 10.30.12.png",
            "스크린샷 2026-12-20 오후 3.30.12.png",
            "Снимок экрана 2026-12-20 в 10.30.12.png",
            "Skärmavbild 2026-12-20 kl. 10.30.12.png",
        ]
        for name in screenshots {
            XCTAssertEqual(ScreenshotMatcher.classify(filename: name), .screenshot, name)
        }

        let recordings = [
            "Bildschirmaufnahme 2026-12-20 um 10.30.12.mov",
            "Enregistrement de l’écran 2026-12-20 à 10.30.12.mov",
            "画面収録 2026-12-20 10.30.12.mov",
        ]
        for name in recordings {
            XCTAssertEqual(ScreenshotMatcher.classify(filename: name), .recording, name)
        }
    }

    func testCustomPrefixFromScreencaptureDefaults() {
        // `defaults write com.apple.screencapture name "Shot"` changes the prefix.
        XCTAssertEqual(ScreenshotMatcher.classify(filename: "Shot 2026-12-20 at 10.30.12.png"), .screenshot)
    }

    func testOtherFilesAreIgnored() {
        let others = [
            "notes.txt",
            "photo.png",
            "IMG_1234.HEIC",
            "Screenshot.png",
            "Screenshot 2026-12-20 at 10.30.12.txt",
            "Screen Recording 2026-12-20 at 10.30.12.png.download",
            "Invoice 2026-12-20.pdf",
            "Report 2026-12-20 final version 2.pdf",
            "movie.mov",
            ".Screenshot 2026-12-20 at 10.30.12.png",
            "Screenshot 2026-12-20 at 10.30.12",
            "",
        ]
        for name in others {
            XCTAssertNil(ScreenshotMatcher.classify(filename: name), name)
        }
    }

    func testImageNamedLikeARecordingIsNotARecording() {
        // The date shape still makes it a capture, but the extension decides the kind.
        XCTAssertEqual(ScreenshotMatcher.classify(filename: "Screen Recording 2026-12-20 at 10.30.12.png"), .screenshot)
    }

    func testScreenshotLocationOverride() {
        let custom = ScreenshotLocation.resolve(override: "~/Pictures/Shots")
        XCTAssertEqual(custom.path, NSHomeDirectory() + "/Pictures/Shots")

        let fallback = ScreenshotLocation.resolve(override: nil)
        XCTAssertEqual(fallback, ScreenshotLocation.systemDefault())
        XCTAssertEqual(ScreenshotLocation.resolve(override: ""), ScreenshotLocation.systemDefault())
    }
}
