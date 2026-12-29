import CoreGraphics
import Foundation
import ImageIO
import Vision

// ---------------------------------------------------------------------------
// ScreenText — controls whose words are on screen but not in the tree
//
// The vision model finds anything, in about a second. Many controls it is
// asked for carry their name as plain text, and reading that takes a tenth of
// it. Only one line that says exactly what was asked for counts: a word in
// the middle of a paragraph is no button. Everything else stays with the model.
// ---------------------------------------------------------------------------

/// One line of text on an image; `frame` runs from 0 to 1, from the top left.
public struct ScreenLine: Sendable, Equatable {
    public var text: String
    public var frame: CGRect

    public init(text: String, frame: CGRect) {
        self.text = text
        self.frame = frame
    }
}

/// Runs work that may take far too long, one at a time. Work that was given up
/// on goes on, and until it ends nothing else is started.
final class ImpatientRunner: @unchecked Sendable {
    private let lock = NSLock()
    private var busy = false

    /// The result, or nil when it takes longer than `limitMs`.
    func run<T: Sendable>(limitMs: Int, _ work: @escaping @Sendable () -> T) -> T? {
        lock.lock()
        let wasBusy = busy
        busy = true
        lock.unlock()
        if wasBusy { return nil }
        let box = ResultBox<T>()
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            box.value = work()
            lock.lock()
            busy = false
            lock.unlock()
            done.signal()
        }
        return done.wait(timeout: .now() + .milliseconds(limitMs)) == .success ? box.value : nil
    }
}

private final class ResultBox<T>: @unchecked Sendable {
    var value: T?
}

private let textReader = ImpatientRunner()

/// Every line of text on the image; empty when it cannot be read in time. That
/// takes some 50 ms, but macOS prepares its text model on the very first use,
/// for as long as 25 s. The vision model answers meanwhile.
public func readScreenText(_ path: URL, limitMs: Int = 400) -> [ScreenLine] {
    // Loaded here: the caller may delete the file as soon as this returns.
    guard let data = try? Data(contentsOf: path) else { return [] }
    return textReader.run(limitMs: limitMs) { recognizeLines(data) } ?? []
}

private func recognizeLines(_ data: Data) -> [ScreenLine] {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
        let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else { return [] }
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    // Names of controls are not sentences: a "corrected" one is another one.
    request.usesLanguageCorrection = false
    let supported = (try? request.supportedRecognitionLanguages()) ?? []
    let preferred = Locale.preferredLanguages.compactMap { language in
        supported.first { $0 == language } ?? supported.first { $0.prefix(2) == language.prefix(2) }
    }
    request.recognitionLanguages = preferred.contains("en-US") ? preferred : preferred + ["en-US"]
    try? VNImageRequestHandler(cgImage: image).perform([request])
    return (request.results ?? []).compactMap { line in
        guard let text = line.topCandidates(1).first?.string else { return nil }
        let box = line.boundingBox
        return ScreenLine(
            text: text, frame: CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
        )
    }
}

/// The one line that says `phrase` and nothing else, inside `area` when given
/// (0 to 1, like the lines). nil when there is none, or more than one.
public func lineSaying(_ phrase: String, in lines: [ScreenLine], area: CGRect? = nil) -> ScreenLine? {
    let wanted = words(phrase)
    guard wanted.joined().count > 1 else { return nil }
    let matches = lines.filter { line in
        guard area.map({ $0.contains(CGPoint(x: line.frame.midX, y: line.frame.midY)) }) ?? true else { return false }
        return words(line.text) == wanted
    }
    return matches.count == 1 ? matches[0] : nil
}
