import ClipLensCore
import CoreGraphics
import CoreText
import Foundation
import Vision

/// Finds lines of text in a picture. ClipLens uses Apple Vision. Another
/// engine that runs on this Mac can take its place by conforming to this.
protocol OCREngine: Sendable {
    func supportedLanguages() -> [String]
    func recognize(_ picture: CapturedImage, options: RecognitionOptions) async throws -> [RecognizedLine]
}

struct RecognitionOptions: Sendable {
    /// Languages to expect, most likely first.
    var languages: [String]
    var detectsLanguage: Bool
    var correctsLanguage: Bool
}

final class OCRService: Sendable {
    private let engine: OCREngine
    /// Asking for these takes long enough to delay a menu, so it happens
    /// once and in the background.
    private let supportedLanguages: Task<[String], Never>

    init(engine: OCREngine = VisionOCREngine()) {
        self.engine = engine
        supportedLanguages = Task.detached(priority: .utility) { engine.supportedLanguages() }
    }

    /// The languages to offer in menus.
    func languages() async -> [RecognitionLanguage] {
        RecognitionLanguage.menu(supportedTags: await supportedLanguages.value)
    }

    /// Returns an empty string when there is no text.
    func text(in picture: CapturedImage, mode: OutputMode, language: RecognitionLanguage) async throws -> String {
        let supported = await supportedLanguages.value
        let chosen = language.resolved(in: RecognitionLanguage.menu(supportedTags: supported)).visionTag
        let hints = RecognitionLanguage.hints(preferredTags: Locale.preferredLanguages, supportedTags: supported)
        let lines = try await engine.recognize(picture, options: RecognitionOptions(
            languages: chosen.map { [$0] } ?? hints,
            detectsLanguage: chosen == nil,
            correctsLanguage: mode.usesLanguageCorrection))
        return TextFormatter().format(lines, mode: mode)
    }

    // MARK: - Sample text

    private static let sample = "ClipLens 12345"

    /// Reads drawn text, without capturing the screen or copying anything.
    func readsSampleCorrectly() async throws -> Bool {
        guard let picture = Self.drawSample() else { return false }
        return try await text(in: picture, mode: .code, language: .automatic) == Self.sample
    }

    /// Makes Vision load the models it needs for these settings, so that the
    /// first real capture does not have to wait for them.
    func warmUp(mode: OutputMode, language: RecognitionLanguage) async {
        guard let picture = Self.drawSample() else { return }
        _ = try? await text(in: picture, mode: mode, language: language)
    }

    private static func drawSample() -> CapturedImage? {
        let size = CGSize(width: 900, height: 160)
        guard let context = CGContext(
            data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(origin: .zero, size: size))
        context.textPosition = CGPoint(x: 40, y: 50)
        let font = CTFontCreateWithName("Menlo" as CFString, 64, nil)
        let text = NSAttributedString(string: sample, attributes: [.init(kCTFontAttributeName as String): font])
        CTLineDraw(CTLineCreateWithAttributedString(text), context)
        return context.makeImage().map { CapturedImage(image: $0, scale: 2) }
    }
}

/// Text recognition with Apple Vision, on this Mac and without a network.
struct VisionOCREngine: OCREngine {

    func supportedLanguages() -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        return (try? request.supportedRecognitionLanguages()) ?? []
    }

    func recognize(_ picture: CapturedImage, options: RecognitionOptions) async throws -> [RecognizedLine] {
        let plan = RecognitionPlan(
            width: picture.image.width, height: picture.image.height, displayScale: picture.scale)
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = options.correctsLanguage
        request.automaticallyDetectsLanguage = options.detectsLanguage
        request.minimumTextHeight = plan.minimumTextHeight
        if !options.languages.isEmpty { request.recognitionLanguages = options.languages }

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                // Vision blocks its thread, so keep it off Swift's own pool.
                DispatchQueue.global(qos: .userInitiated).async {
                    continuation.resume(with: Result { try perform(request, on: picture.image, plan: plan) })
                }
            }
        } onCancel: {
            request.cancel()
        }
    }

    private func perform(
        _ request: VNRecognizeTextRequest, on image: CGImage, plan: RecognitionPlan
    ) throws -> [RecognizedLine] {
        // Frees the enlarged picture and Vision's own copies right away.
        try autoreleasepool { () throws -> [RecognizedLine] in
            let picture = prepare(image, plan: plan) ?? image
            try VNImageRequestHandler(cgImage: picture, options: [:]).perform([request])
            var lines: [RecognizedLine] = []
            for observation in request.results ?? [] {
                guard let best = observation.topCandidates(1).first else { continue }
                lines.append(RecognizedLine(text: best.string, box: observation.boundingBox))
            }
            return lines
        }
    }

    /// Enlarges the picture and adds a margin in its background color where
    /// the plan asks for it. Returns nil when the picture is fine as it is.
    private func prepare(_ image: CGImage, plan: RecognitionPlan) -> CGImage? {
        guard plan.needsCanvas, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                data: nil, width: plan.canvasWidth, height: plan.canvasHeight, bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }

        let canvas = CGRect(x: 0, y: 0, width: plan.canvasWidth, height: plan.canvasHeight)
        let content = canvas.insetBy(dx: CGFloat(plan.margin), dy: CGFloat(plan.margin))
        context.interpolationQuality = .high
        context.draw(image, in: content)

        if plan.margin > 0, let background = edgeColor(of: content, in: context, space: space) {
            context.setFillColor(background)
            for side in OverlayLayout.surroundings(of: content, in: canvas) { context.fill(side) }
        }
        return context.makeImage()
    }

    private func edgeColor(of area: CGRect, in context: CGContext, space: CGColorSpace) -> CGColor? {
        guard let data = context.data else { return nil }
        let pixels = UnsafeRawBufferPointer(start: data, count: context.bytesPerRow * context.height)
        guard let color = PixelColor.alongEdge(
            ofRGBA: pixels, bytesPerRow: context.bytesPerRow,
            x: Int(area.minX), y: Int(area.minY), width: Int(area.width), height: Int(area.height))
        else { return nil }
        let components = [color.red, color.green, color.blue, 255].map { CGFloat($0) / 255 }
        return CGColor(colorSpace: space, components: components)
    }
}
