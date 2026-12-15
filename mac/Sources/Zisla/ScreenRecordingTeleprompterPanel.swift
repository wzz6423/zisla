import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

@MainActor
final class ScreenRecordingTeleprompterPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    init(screen: NSScreen?) {
        let size = CGSize(width: 640, height: 300)
        let bounds = (screen ?? NSScreen.main)?.visibleFrame ?? CGRect(origin: .zero, size: size)
        let frame = ScreenRecordingCaptureBarGeometry.panelFrame(size: size, in: bounds,
                                                                 center: CGPoint(x: bounds.midX, y: bounds.maxY - size.height / 2 - 24))
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel, .resizable],
                   backing: .buffered, defer: false)
        minSize = NSSize(width: 400, height: 180)
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        setAccessibilityIdentifier("screenRecording.teleprompterPanel")
    }

    func installContent(model: ScreenRecordingStudioModel, languageStore: AppLanguageStore) {
        title = AppLocalization.text("提词器")
        let header = ScreenRecordingTeleprompterHeader(model: model, windowID: CGWindowID(windowNumber))
        let view = TeleprompterView(recordingHeader: header) { model.showsTeleprompter = false }
        let host = NSHostingView(rootView: AppLanguageEnvironment(languageStore: languageStore, content: view))
        host.sizingOptions = []
        contentView = host
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        TextEditingCommands.performKeyEquivalent(with: event, in: self) || super.performKeyEquivalent(with: event)
    }
}

struct ScreenRecordingTeleprompterHeader: View {
    @ObservedObject var model: ScreenRecordingStudioModel
    let windowID: CGWindowID

    var body: some View {
        HStack(spacing: 8) {
            ScreenRecordingCaptureBarDragHandle()
                .frame(width: 28, height: 28)
                .help(AppLocalization.text("拖动工具栏"))
            if model.configuration.mode != .window {
                Toggle(AppLocalization.text("录制提词器"), isOn: Binding(
                    get: { model.configuration.teleprompterWindowID == windowID },
                    set: { model.configuration.teleprompterWindowID = $0 ? windowID : nil }
                ))
                .disabled(model.isRecording)
                .accessibilityIdentifier("screenRecording.includesTeleprompter")
                .padding(.trailing, 10)
            }
        }
        .font(.callout)
        .environment(\.colorScheme, .dark)
        .padding(.horizontal, 6)
        .background(.black.opacity(0.75), in: Capsule())
        .padding(.top, 8)
    }
}
