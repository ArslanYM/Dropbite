import Foundation
import Vision

/// On-device text recognition for screenshots, using the Vision framework.
/// Requests run one at a time on a low-priority queue so a burst of screenshots
/// never competes with the UI.
final class OCRService: @unchecked Sendable {
    private let queue = DispatchQueue(label: "io.github.arslanym.dropbite.ocr", qos: .utility)

    /// Returns the recognized text, one line per text block, or nil if the image could not be read.
    func recognizeText(at url: URL) async -> String? {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: Self.recognize(url))
            }
        }
    }

    private static func recognize(_ url: URL) -> String? {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true

        let handler = VNImageRequestHandler(url: url, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return nil
        }
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        return lines.joined(separator: "\n")
    }
}
