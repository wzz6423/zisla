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
    return textReader.run(limitMs: limitMs) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return [] }
        return recognizeLines(image)
    } ?? []
}

/// Every line in one part of a display, `area` from 0 to 1, with frames on the
/// whole of it. The model's picture of a large display is too small to read;
/// this part is taken again in full size. nil when it cannot be.
func readScreenText(on display: DisplayGeometry, area: CGRect, limitMs: Int = 600) -> [ScreenLine]? {
    let part = area.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
    guard !part.isEmpty, let image = screenImage(display, maxWidth: SCREEN_TEXT_MAX_WIDTH, area: CGRect(
        x: part.minX * display.width, y: part.minY * display.height,
        width: part.width * display.width, height: part.height * display.height
    )) else { return nil }
    return textReader.run(limitMs: limitMs) { recognizeLines(image).map { placed($0, in: part) } }
}

/// A line read from one part of an image, where it is on the whole of it.
func placed(_ line: ScreenLine, in part: CGRect) -> ScreenLine {
    ScreenLine(text: line.text, frame: CGRect(
        x: part.minX + line.frame.minX * part.width, y: part.minY + line.frame.minY * part.height,
        width: line.frame.width * part.width, height: line.frame.height * part.height
    ))
}

/// Enough for a window that fills a Retina display.
let SCREEN_TEXT_MAX_WIDTH: UInt32 = 2880

private let cachedRecognitionLanguages: [String] = {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    let supported = (try? request.supportedRecognitionLanguages()) ?? []
    let preferred = Locale.preferredLanguages.compactMap { language in
        supported.first { $0 == language } ?? supported.first { $0.prefix(2) == language.prefix(2) }
    }
    return preferred.contains("en-US") ? preferred : preferred + ["en-US"]
}()

private func recognizeLines(_ image: CGImage) -> [ScreenLine] {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    // Names of controls are not sentences: a "corrected" one is another one.
    request.usesLanguageCorrection = false
    request.recognitionLanguages = cachedRecognitionLanguages
    try? VNImageRequestHandler(cgImage: image).perform([request])
    return (request.results ?? []).compactMap { line in
        guard let text = line.topCandidates(1).first?.string else { return nil }
        let box = line.boundingBox
        return ScreenLine(
            text: text, frame: CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
        )
    }
}

/// What an icon beside a label is misread as. Any other character may be a
/// word of its own: "不保存更改" is "don't save", "已发送邮件" is "sent mail".
private let iconMisreadings = Set("品口日田回目囗凸凹吕呂器")

private func looksLikeIcon(_ text: Substring) -> Bool {
    guard text.count == 1, let character = text.first else { return false }
    return iconMisreadings.contains(character) || (character.isASCII && character.isLetter)
}

/// The one line that says `phrase` and nothing else, inside `area` when given
/// (0 to 1, like the lines). Falls back to a single leading 1-character OCR
/// icon artifact (e.g. "品 工作台" from a sidebar icon beside the label) when
/// no exact match exists. nil when there is none, or more than one.
public func lineSaying(_ phrase: String, in lines: [ScreenLine], area: CGRect? = nil) -> ScreenLine? {
    let wanted = words(phrase)
    guard wanted.joined().count > 1 else { return nil }
    let inArea = lines.filter { line in
        area.map { $0.contains(CGPoint(x: line.frame.midX, y: line.frame.midY)) } ?? true
    }
    let exact = inArea.filter { words($0.text) == wanted }
    if exact.count == 1 { return exact[0] }
    guard exact.isEmpty else { return nil }
    let iconPrefixed = inArea.filter { line in
        let tokens = words(line.text)
        if tokens.count == wanted.count + 1, looksLikeIcon(tokens[0][...]), Array(tokens.dropFirst()) == wanted {
            return true
        }
        // Vision OCR on Retina often merges a leading icon glyph directly onto
        // a CJK label with no space (e.g. "品工作台"). Require 3+ chars to
        // avoid 2-char verb+noun collisions like "发消息" matching "消息".
        return tokens.count == 1 && wanted.count == 1
            && wanted[0].count >= 3 && !wanted[0].allSatisfy(\.isASCII)
            && tokens[0].hasSuffix(wanted[0]) && looksLikeIcon(tokens[0].dropLast(wanted[0].count))
    }
    return iconPrefixed.count == 1 ? iconPrefixed[0] : nil
}

/// The line the model picks for `task` out of the text on the screen, as it
/// picks a control out of the tree; nil when it finds none it is sure of, or
/// when the same words are on the screen twice.
func pickedLine(
    _ task: String, in lines: [ScreenLine], area: CGRect? = nil, model: any Model, threshold: Double
) throws -> ScreenLine? {
    var taskWords = Set(words(task))
    if let target = Language.clickTarget(task) { taskWords.formUnion(words(target)) }
    let inside = lines.filter { line in
        guard area.map({ $0.contains(CGPoint(x: line.frame.midX, y: line.frame.midY)) }) ?? true else { return false }
        // A sentence is no control, and one letter is mostly a misread icon.
        return line.text.count > 1 && line.text.count <= 60
    }
    let ranked = inside.enumerated()
        .map { (order: $0.offset, line: $0.element, score: labelScore($0.element.text, taskWords: taskWords)) }
        .sorted { ($0.score, $1.order) > ($1.score, $0.order) }
        .prefix(SCREEN_TEXT_LINES).sorted { $0.order < $1.order }.map(\.line)
    guard !ranked.isEmpty else { return nil }
    let elements = ranked.map { ModelElement(role: "AXButton", label: $0.text) }
    let decision = try model.decide(elements, task: task, shortlist: nil)
    guard let index = decision.index, index < ranked.count, decision.p >= threshold else { return nil }
    let picked = ranked[index]
    // The second look large screens get too: the best of a bad list is no target.
    guard let verified = try? model.verify(label: picked.text, role: "AXButton", task: task), verified.pYes >= 0.5
    else { return nil }
    return inside.filter { words($0.text) == words(picked.text) }.count == 1 ? picked : nil
}

/// As many as the decide prompt can address.
let SCREEN_TEXT_LINES = 51
