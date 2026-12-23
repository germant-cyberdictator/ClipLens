import Foundation
import Vision
import CoreGraphics
import CoreText
import ClipLensCore

/// The single entry point for text recognition.
///
/// `OCREngine` is a protocol so a future local Hugging Face engine can
/// be swapped in without touching capture or UI code. The only
/// implementation today is the on-device Vision engine; no models are
/// downloaded and nothing leaves the Mac.
public protocol OCREngine: Sendable {
    func recognize(
        image: CGImage,
        language: RecognitionLanguage,
        mode: OutputMode,
        availableLanguages: [RecognitionLanguage]
    ) async throws -> [RecognizedLine]
}

public enum OCRError: LocalizedError, Sendable {
    case unsupportedLanguage(RecognitionLanguage)
    case requestFailed(String)

    public var errorDescription: String? {
        switch self {
        case .unsupportedLanguage(let language):
            return "The installed Vision revision does not support \(language.displayName)."
        case .requestFailed(let message):
            return "Text recognition failed: \(message)"
        }
    }
}

/// On-device recognition with `VNRecognizeTextRequest` in accurate
/// mode. Runs off the main thread; the caller hands it a `CGImage`
/// that is released as soon as the request completes.
public final class VisionOCREngine: OCREngine, @unchecked Sendable {

    public init() {}

    /// The Vision revision this engine actually uses for recognition.
    /// Language discovery must query this same revision, otherwise
    /// the menu may offer languages the request cannot use (or hide
    /// ones it can).
    public var activeRevision: Int {
        VNRecognizeTextRequest.defaultRevision
    }

    public func recognize(
        image: CGImage,
        language: RecognitionLanguage,
        mode: OutputMode,
        availableLanguages: [RecognitionLanguage]
    ) async throws -> [RecognizedLine] {
        // Resolve the language: an explicit choice that the installed
        // Vision revision does not support is an error, not a silent
        // fallback. "Automatic" lets Vision pick.
        var recognitionLanguages: [String] = []
        if let tag = language.visionLanguageTag {
            guard availableLanguages.contains(language) else {
                throw OCRError.unsupportedLanguage(language)
            }
            recognitionLanguages = [tag]
        }

        let languages = recognitionLanguages
        let revision = activeRevision
        // Perform on a background queue so the UI never blocks.
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest()
                request.revision = revision
                request.recognitionLevel = .accurate
                request.automaticallyDetectsLanguage = languages.isEmpty
                request.usesLanguageCorrection = !mode.disablesLanguageCorrection
                if !languages.isEmpty { request.recognitionLanguages = languages }
                let handler = VNImageRequestHandler(cgImage: image, options: [:])
                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(throwing: OCRError.requestFailed(error.localizedDescription))
                    return
                }
                let observations = request.results ?? []
                var lines: [RecognizedLine] = []
                for observation in observations {
                    guard let candidate = observation.topCandidates(1).first else { continue }
                    lines.append(RecognizedLine(
                        text: candidate.string,
                        boundingBox: NormalizedRect(
                            x: observation.boundingBox.origin.x,
                            y: observation.boundingBox.origin.y,
                            width: observation.boundingBox.width,
                            height: observation.boundingBox.height
                        )
                    ))
                }
                continuation.resume(returning: lines)
            }
        }
    }
}

/// Facade combining engine + formatter. Returns formatted plain text,
/// or throws when recognition produced nothing usable.
public final class OCRService: Sendable {
    private let engine: OCREngine
    private let formatter = TextFormatter()

    public init(engine: OCREngine) {
        self.engine = engine
    }

    func selfTest() async throws -> Bool {
        let sample = "ClipLens 12345"
        guard let ctx = CGContext(data: nil, width: 900, height: 160, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw OCRError.requestFailed("Unable to draw test sample") }
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 900, height: 160))
        ctx.textPosition = CGPoint(x: 40, y: 50)
        let font = CTFontCreateWithName("Menlo" as CFString, 64, nil)
        let string = NSAttributedString(string: sample, attributes: [.init(kCTFontAttributeName as String): font])
        CTLineDraw(CTLineCreateWithAttributedString(string), ctx)
        guard let image = ctx.makeImage() else { throw OCRError.requestFailed("No test image") }
        let result = try await recognizeText(image: image, language: .english,
                                             mode: .code, availableLanguages: [.english])
        return result == sample
    }

    public func recognizeText(
        image: CGImage,
        language: RecognitionLanguage,
        mode: OutputMode,
        availableLanguages: [RecognitionLanguage]
    ) async throws -> String {
        let lines = try await engine.recognize(
            image: image, language: language, mode: mode,
            availableLanguages: availableLanguages
        )
        let formatted = formatter.format(lines, mode: mode)
        guard !formatted.isEmpty else {
            throw OCRError.requestFailed("No text was found in the selection.")
        }
        return formatted
    }
}
