import AppKit
import SwiftUI
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

@MainActor
@Suite(.serialized)
struct ScreenshotToolAttributesLayoutTests {
    @Test(arguments: [ScreenshotTool.rectangle, .ellipse, .brush, .highlighter, .arrow, .number, .text, .mosaic],
          AppLanguage.allCases)
    func toolAttributesKeepCompleteLabelsInOneRow(tool: ScreenshotTool, language: AppLanguage) async throws {
        let previousArguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        var arguments = previousArguments
        arguments[AppLocalization.defaultsKey] = language.rawValue
        UserDefaults.standard.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
        defer { UserDefaults.standard.setVolatileDomain(previousArguments, forName: UserDefaults.argumentDomain) }
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let suiteName = "ScreenshotToolAttributesLayout.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let settings = FeatureSettingsStore(defaults: defaults)
        if tool == .mosaic { settings.settings.islandVisualStyle = .transparent }
        defer { settings.flushPendingChanges() }
        let image = NSImage(size: CGSize(width: 80, height: 50))
        let model = ScreenshotEditorModel(image: image)
        let editor = ScreenshotEditorView(
            model: model, selectionState: ScreenshotAnnotationSelectionState(), settingsStore: settings,
            onClose: {}, onCopy: {}, onPinToggle: { _ in }, onLongCapture: {}
        )
        let host = NSHostingView(rootView: Group {
            if tool == .mosaic { editor.obscurePopoverContent }
            else { editor.toolAttributesMenu(for: tool) }
        }
        .environment(\.locale, language.locale)
        .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight))
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: host.fittingSize),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        for _ in 0..<3 {
            window.setContentSize(host.fittingSize)
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
        if tool.supportsSmartRegion { #expect(host.fittingSize.width <= 720) }
        var frames: [String: [CGRect]] = [:]
        func visit(_ object: NSObject) {
            func value(_ key: String) -> Any? {
                object.responds(to: NSSelectorFromString(key)) ? object.value(forKey: key) : nil
            }
            let label = ["accessibilityTitle", "accessibilityLabel", "accessibilityValue"]
                .compactMap { value($0) as? String }.first { !$0.isEmpty }
            if let element = object as? any NSAccessibilityElementProtocol, let label {
                frames[label, default: []].append(host.convert(window.convertFromScreen(element.accessibilityFrame()), from: nil))
            }
            for child in value("accessibilityChildren") as? [NSObject] ?? [] { visit(child) }
        }
        visit(host)
        if tool == .mosaic {
            let lensClearance: CGFloat = 14
            for key in ["矩形", "画笔", "智能打码"] {
                let text = AppLocalization.string(key, language: language)
                let frame = try #require(frames[text]?.first, "Missing \(text) in \(frames.keys.sorted())")
                #expect(frame.height > 0)
                #expect(frame.minY >= lensClearance)
                #expect(host.bounds.maxY - frame.maxY >= lensClearance)
            }
            return
        }
        #expect(host.fittingSize.height == ScreenshotToolbarLayout.height)
        let keys = switch tool {
        case .rectangle: ["颜色", "粗细", "圆角"]
        case .highlighter: ["颜色", "粗细", "保留左右标记"]
        case .number: ["颜色", "大小"]
        case .text: ["颜色", "字号"]
        default: ["颜色", "粗细"]
        }
        for key in keys {
            let text = AppLocalization.string(key, language: language)
            let frame = try #require(frames[text]?.max { $0.width < $1.width }, "Missing \(language.rawValue) label: \(text)")
            let font = NSFont.systemFont(ofSize: 12, weight: key == "保留左右标记" ? .regular : .semibold)
            let naturalWidth = (text as NSString).size(withAttributes: [.font: font]).width
            #expect(frame.width + 1 >= naturalWidth,
                    "\(tool.rawValue) \(language.rawValue) \(text) requires \(naturalWidth)pt but receives \(frame.width)pt")
            #expect(host.bounds.insetBy(dx: -1, dy: -1).contains(frame),
                    "\(tool.rawValue) \(language.rawValue) \(text) must remain inside the 38pt toolbar")
            #expect(abs(frame.midY - host.bounds.midY) <= 1,
                    "\(tool.rawValue) \(language.rawValue) \(text) must stay on the same row")
        }
        if tool.supportsSmartRegion {
            let label = AppLocalization.string("智能框选", language: language)
            let controls = try #require(frames[label])
            #expect(controls.contains { host.bounds.insetBy(dx: -1, dy: -1).contains($0) })
            #expect(controls.contains { abs($0.midY - host.bounds.midY) <= 1 })
        }
        #expect(frames[AppLocalization.string("批注（可选）", language: language)] == nil)
        #expect(model.image === image && model.annotations.isEmpty && !model.canUndo)
        #expect(model.highlighterShowsMarkers)
        #expect(!window.isVisible && !window.isKeyWindow)
    }
}
