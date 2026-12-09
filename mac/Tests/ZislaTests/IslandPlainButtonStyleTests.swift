import AppKit
import SwiftUI
import Testing
import ZislaCore

@testable import Zisla

@MainActor
@Suite(.serialized)
struct IslandPlainButtonStyleTests {
    @Test(arguments: [false, true], [false, true])
    func borderedControlsPreserveTheirNativeFlatRendering(prominent: Bool, enabled: Bool) throws {
        let original = prominent
            ? try render(button.buttonStyle(.borderedProminent).disabled(!enabled))
            : try render(button.buttonStyle(.bordered).disabled(!enabled))
        let flat = try render(button.buttonStyle(IslandBorderedButtonStyle(prominent: prominent)).disabled(!enabled))
        let raised = try render(button.buttonStyle(IslandBorderedButtonStyle(prominent: prominent))
            .environment(\.islandControlStyle, .skeuomorphic).disabled(!enabled))
        #expect(original == flat, "Flat controls must preserve the native bordered and prominent variants")
        #expect(raised != flat, "Bordered island actions must also adopt the selected look")
    }

    @Test(arguments: [false, true], [false, true])
    func flatRenderingExactlyMatchesPlain(enabled: Bool, addsSurface: Bool) throws {
        let original = try render(button.buttonStyle(.plain).disabled(!enabled))
        let styled = try render(button.buttonStyle(IslandPlainButtonStyle(addsSurface: addsSurface))
            .environment(\.islandControlStyle, .flat).disabled(!enabled))
        #expect(original == styled, "Flat buttons must retain plain rendering, including disabled feedback")
    }

    @Test
    func bareSurfaceStaysBorderlessAtRestAndHonorsDisabledState() throws {
        let flat = try render(button.buttonStyle(IslandPlainButtonStyle(addsSurface: true)))
        let passthrough = try render(button.buttonStyle(IslandPlainButtonStyle())
            .environment(\.islandControlStyle, .skeuomorphic))
        let resting = try render(button.buttonStyle(IslandPlainButtonStyle(addsSurface: true))
            .environment(\.islandControlStyle, .skeuomorphic))
        let disabled = try render(button.buttonStyle(IslandPlainButtonStyle(addsSurface: true))
            .environment(\.islandControlStyle, .skeuomorphic).disabled(true))
        #expect(flat == passthrough, "Existing surfaces must not receive a second surface")
        #expect(resting == flat, "Bare inline actions must remain clean and borderless at rest")
        #expect(disabled != resting, "Disabled controls must retain their native feedback")
    }

    @Test(arguments: [IslandControlStyle.flat, .skeuomorphic], [false, true])
    func realPressReachesTheLabelWithoutChangingItsIdentity(style: IslandControlStyle, enabled: Bool) async throws {
        _ = NSApplication.shared
        let observation = PressObservation()
        let host = NSHostingView(rootView: Button { observation.actions += 1 } label: {
            PressProbe(observation: observation)
                .frame(width: 80, height: 30)
        }
        .buttonStyle(IslandPlainButtonStyle(addsSurface: true))
        .environment(\.islandControlStyle, style)
        .disabled(!enabled)
        .padding(20)
        .background(.black))
        host.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(x: -100_000, y: -100_000, width: 120, height: 70),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.contentView = nil; window.close() }
        await settle(host)
        let identity = try #require(observation.identity)
        let resting = try snapshot(host)
        try send(.leftMouseDown, to: window)
        await settle(host)
        let pressed = try snapshot(host)
        #expect(observation.pressed == enabled, "ButtonStyle must forward the real pressed state into its label")
        #expect(observation.identity == identity, "Press feedback must not replace stateful labels")
        if enabled && style == .skeuomorphic {
            #expect(resting != pressed, "A real press must visibly change the surface inside the label")
        } else {
            #expect(resting == pressed, "Flat and disabled buttons must not move during a press")
        }
        try send(.leftMouseUp, to: window)
        await settle(host)
        #expect(!observation.pressed)
        #expect(observation.actions == (enabled ? 1 : 0), "Disabled buttons must never run their action")
        #expect(observation.identity == identity)
    }

    private var button: some View {
        Button {} label: {
            Image(systemName: "speaker.wave.2.fill")
                .frame(width: 32, height: 32)
        }
    }

    private func render(_ content: some View) throws -> Data {
        let renderer = ImageRenderer(content: content.padding(8).background(.black)
            .environment(\.colorScheme, .dark))
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return try #require(NSBitmapImageRep(cgImage: image)
            .representation(using: .png, properties: [:]))
    }

    private func snapshot(_ view: NSView) throws -> Data {
        let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        return try #require(bitmap.representation(using: .png, properties: [:]))
    }

    private func send(_ type: NSEvent.EventType, to window: NSWindow) throws {
        window.sendEvent(try #require(NSEvent.mouseEvent(with: type, location: CGPoint(x: 60, y: 35),
                                                         modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                         windowNumber: window.windowNumber, context: nil, eventNumber: 1,
                                                         clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0)))
    }

    private func settle(_ view: NSView) async {
        for _ in 0..<3 {
            view.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }
    }
}

@MainActor
private final class PressObservation {
    var pressed = false
    var identity: UUID?
    var actions = 0
}

private struct PressProbe: View {
    let observation: PressObservation
    @Environment(\.islandControlPressed) private var pressed
    @State private var identity = UUID()

    var body: some View {
        Text("Action")
            .onAppear { observation.identity = identity; observation.pressed = pressed }
            .onChange(of: pressed) { _, value in
                observation.identity = identity
                observation.pressed = value
            }
    }
}
