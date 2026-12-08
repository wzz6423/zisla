import AppKit
import SwiftUI
import Testing
import ZislaCore

@testable import Zisla
@testable import ZislaKit

@MainActor
@Suite(.serialized)
struct MailSelectionViewTests {
    @Test
    func selectedMailSurvivesCollapseAndIsVisibleOnReopen() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        await fixture.refresh(ids: Array(1...12))
        #expect(fixture.showsBody(of: 12), "The newest message is the initial default")

        let scrollView = try #require(fixture.listScrollView)
        let clip = scrollView.contentView
        clip.scroll(to: clip.constrainBoundsRect(clip.bounds.offsetBy(dx: 0, dy: 260)).origin)
        scrollView.reflectScrolledClipView(clip)
        await fixture.layout()
        let row = try fixture.row(5)
        #expect(fixture.isFullyVisible(row, in: scrollView))
        let offset = clip.bounds.minY
        try fixture.press(row)
        await fixture.layout()
        #expect(fixture.showsBody(of: 5), "The fixture must actually open a non-first message")
        #expect(abs(clip.bounds.minY - offset) < 0.5, "Pressing a visible row must not move the list")

        await fixture.setExpanded(false)
        #expect(fixture.listScrollView == nil, "Collapsing must unmount the mail list")
        await fixture.setExpanded(true)
        #expect(fixture.showsBody(of: 5), "Reopening must restore the message the user read")
        let reopenedList = try #require(fixture.listScrollView)
        #expect(fixture.isFullyVisible(try fixture.row(5), in: reopenedList))

        await fixture.refresh(ids: Array(1...13))
        #expect(fixture.showsBody(of: 5), "A new message must not steal the current selection")
        #expect(!fixture.windowIsVisible)
    }

    @Test
    func partialAndFailedRefreshKeepTheSelectionIDUntilAnExhaustedSnapshotLosesIt() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        await fixture.refresh(ids: [1, 2, 3])
        let selected = try #require(fixture.mail.messages.first { $0.messageID == 2 })
        var selection = MailSelection(messageID: selected.id)

        await fixture.refresh(ids: [3, 4], hasMore: true)
        selection.reconcile(mail: fixture.mail)
        #expect(selection.messageID == selected.id, "A partial refresh cannot prove the selected message was removed")
        #expect(selection.selectedMessage(in: fixture.mail.messages)?.messageID == 4, "Details may only use the loaded list")
        await fixture.refresh(ids: [], hasMore: true)
        selection.reconcile(mail: fixture.mail)
        #expect(selection.messageID == selected.id, "An empty page with more results must retain the selection ID")
        #expect(selection.selectedMessage(in: fixture.mail.messages) == nil)

        await fixture.refresh(ids: [3, 4])
        await fixture.refresh(ids: [3, 4], fails: true)
        selection.reconcile(mail: fixture.mail)
        #expect(selection.messageID == selected.id, "A failed refresh must not clear the selection ID")
        await fixture.refresh(ids: [2, 3, 4], hasMore: true)
        selection.reconcile(mail: fixture.mail)
        #expect(selection.selectedMessage(in: fixture.mail.messages) == selected, "The selection resolves again when the message returns")
        await fixture.refresh(ids: [3, 4])
        selection.reconcile(mail: fixture.mail)
        #expect(selection.messageID == fixture.mail.messages.first?.id, "An exhausted successful refresh falls back to the first remaining message")
        await fixture.refresh(ids: [])
        selection.reconcile(mail: fixture.mail)
        #expect(selection.messageID == nil, "An exhausted empty inbox clears the selection")
    }

    @Test
    func switchingAccountsAndRemovingAnAccountUseTheExistingFirstMessageDefault() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        await fixture.refresh(ids: [1, 2, 3])
        var selection = MailSelection(messageID: fixture.mail.messages.last?.id)
        selection.selectAccount("fixture", mail: fixture.mail)
        #expect(selection.accountName == "fixture")
        #expect(selection.messageID == fixture.mail.messages.first?.id)
        selection.selectAccount(nil, mail: fixture.mail)
        #expect(selection.accountName == nil)
        #expect(selection.messageID == fixture.mail.messages.first?.id)

        selection.selectAccount("fixture", mail: fixture.mail)
        await fixture.refresh(ids: [4, 5], accountName: "other")
        selection.reconcile(mail: fixture.mail)
        #expect(selection.accountName == nil)
        #expect(selection.messageID == fixture.mail.messages.first?.id)
        #expect(selection.selectedMessage(in: fixture.mail.loadedMessages(for: selection.accountName))?.accountName == "other")
    }

    private struct Host: View {
        @ObservedObject var mail: MailService
        let isExpanded: Bool
        @State private var selection = MailSelection()

        var body: some View {
            let messages = mail.loadedMessages(for: selection.accountName)
            let selectedMessage = selection.selectedMessage(in: messages)
            Group {
                if isExpanded {
                    HStack(spacing: 0) {
                        MailSelectionScrollView(mail: mail, selection: $selection, onRefresh: {}) {
                            LazyVStack(spacing: 0) {
                                ForEach(messages) { message in
                                    Button(message.title) { selection.messageID = message.id }
                                        .buttonStyle(.plain)
                                        .frame(height: 42)
                                }
                            }
                        }
                        .frame(width: 232)
                        Text(selectedMessage?.body ?? "No selected message")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    Color.clear
                }
            }
            .environment(\.colorScheme, .dark)
            .frame(width: 520, height: 210)
            .background(.black)
        }
    }

    @MainActor
    private final class Fixture {
        let mail: MailService
        private let hosting: NSHostingView<Host>
        private let window: NSPanel
        private let releaseAccessibility: @MainActor () -> Void
        private let snapshot: Snapshot

        private final class Snapshot {
            var value = MailSnapshot(accounts: [], messages: [])
            var fails = false
        }

        init() {
            let snapshot = Snapshot()
            self.snapshot = snapshot
            mail = MailService(
                commandRunner: { _, expectsSnapshot in
                    if snapshot.fails { return .failure(.failed("Synthetic refresh failure")) }
                    return expectsSnapshot ? .success(.snapshot(snapshot.value)) : .success(.succeeded)
                },
                indexReader: MailIndexReader(databaseURL: URL(fileURLWithPath: "/does/not/exist")),
                mailRunning: { true }
            )
            hosting = NSHostingView(rootView: Host(mail: mail, isExpanded: true))
            releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
            hosting.sizingOptions = []
            window = NSPanel(
                contentRect: NSRect(x: -100_000, y: -100_000, width: 520, height: 210),
                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = hosting
        }

        func close() {
            window.contentView = nil
            window.close()
            releaseAccessibility()
        }

        func setExpanded(_ isExpanded: Bool) async {
            hosting.rootView = Host(mail: mail, isExpanded: isExpanded)
            await layout()
        }

        func refresh(ids: [Int], hasMore: Bool = false, fails: Bool = false, accountName: String = "fixture") async {
            snapshot.fails = fails
            snapshot.value = MailSnapshot(
                accounts: [MailScriptAccount(name: accountName, emailAddresses: [])],
                messages: ids.map { id in
                    MailScriptRow(
                        accountName: accountName, messageID: String(id), sender: "Fixture sender",
                        subject: "Fixture subject #\(id)#", body: "Fixture body #\(id)#",
                        receivedAt: Date(timeIntervalSince1970: Double(id)), isRead: true
                    )
                },
                hasMore: hasMore
            )
            await mail.refresh(checkForNewMail: false)
            await layout()
        }

        func layout() async {
            for _ in 0..<5 {
                hosting.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in
                    DispatchQueue.main.async { continuation.resume() }
                }
            }
        }

        var listScrollView: NSScrollView? {
            func findList(_ view: NSView) -> NSScrollView? {
                if let refresh = view as? MailPullToRefreshHost { return refresh.enclosingScrollView }
                return view.subviews.lazy.compactMap(findList).first
            }
            return findList(hosting)
        }

        var windowIsVisible: Bool { window.isVisible }

        private var elements: [NSObject] {
            func descendants(_ view: NSObject) -> [NSObject] {
                let children = attribute("accessibilityChildren", on: view) as? [NSObject] ?? []
                return [view] + children.flatMap(descendants)
            }
            return descendants(hosting)
        }

        private func attribute(_ key: String, on element: NSObject) -> Any? {
            guard element.responds(to: NSSelectorFromString(key)) else { return nil }
            return element.value(forKey: key)
        }

        func showsBody(of id: Int) -> Bool {
            elements.contains {
                attribute("accessibilityRole", on: $0) as? String == NSAccessibility.Role.staticText.rawValue
                    && attribute("accessibilityValue", on: $0) as? String == "Fixture body #\(id)#"
            }
        }

        func row(_ id: Int) throws -> NSObject {
            try #require(elements.first {
                attribute("accessibilityRole", on: $0) as? String == NSAccessibility.Role.button.rawValue
                    && (attribute("accessibilityLabel", on: $0) as? String)?.contains("Fixture subject #\(id)#") == true
            })
        }

        func isFullyVisible(_ row: NSObject, in scrollView: NSScrollView) -> Bool {
            guard let element = row as? any NSAccessibilityElementProtocol else { return false }
            let frame = scrollView.convert(window.convertFromScreen(element.accessibilityFrame()), from: nil)
            return scrollView.bounds.insetBy(dx: -1, dy: -1).contains(frame)
        }

        func press(_ row: NSObject) throws {
            let selector = NSSelectorFromString("accessibilityPerformPress")
            try #require(row.responds(to: selector))
            let action = unsafeBitCast(row.method(for: selector), to: (@convention(c) (NSObject, Selector) -> ObjCBool).self)
            try #require(action(row, selector).boolValue)
        }
    }
}
