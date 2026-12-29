import CoreGraphics
import Foundation
import Testing
@testable import Zisla

struct GlideExecutionTests {
    private static func makeGrayFrame(
        width: Int = 256,
        height: Int = 160,
        background: CGFloat = 0,
        rects: [(CGRect, CGFloat)] = []
    ) -> CGImage {
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        )!
        context.setFillColor(gray: background, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        for (rect, shade) in rects {
            context.setFillColor(gray: shade, alpha: 1)
            context.fill(rect)
        }
        return context.makeImage()!
    }

    @Test
    func backgroundClickRejectsHoverNoiseAndMissingFrames() {
        let staticFrame = Self.makeGrayFrame()
        let subtleLocalHover = Self.makeGrayFrame(rects: [(CGRect(x: 112, y: 64, width: 32, height: 32), 24.0 / 255.0)])
        let subtleWideTint = Self.makeGrayFrame(rects: [(CGRect(x: 180, y: 12, width: 48, height: 48), 12.0 / 255.0)])
        let realLocalFlip = Self.makeGrayFrame(rects: [(CGRect(x: 112, y: 64, width: 32, height: 32), 1.0)])
        let realDistantFlip = Self.makeGrayFrame(rects: [(CGRect(x: 200, y: 12, width: 24, height: 24), 1.0)])
        let center = CGPoint(x: 500, y: 500)

        // Missing frames must not be treated as proof that a background click took effect.
        #expect(!GlideScreen.didBackgroundClickTakeEffect(
            observation: staticFrame, before: nil, after: realLocalFlip, at: center,
            stateChanged: false, windowButton: nil, windowActionConfirmed: false
        ))
        #expect(!GlideScreen.didBackgroundClickTakeEffect(
            observation: staticFrame, before: staticFrame, after: nil, at: center,
            stateChanged: false, windowButton: nil, windowActionConfirmed: false
        ))
        // Subtle hover highlight at the clicked point or across a button-sized region must trigger foreground fallback.
        #expect(!GlideScreen.didBackgroundClickTakeEffect(
            observation: staticFrame, before: staticFrame, after: subtleLocalHover, at: center,
            stateChanged: false, windowButton: nil, windowActionConfirmed: false
        ))
        #expect(!GlideScreen.didBackgroundClickTakeEffect(
            observation: staticFrame, before: staticFrame, after: subtleWideTint, at: center,
            stateChanged: false, windowButton: nil, windowActionConfirmed: false
        ))
        #expect(GlideScreen.didBackgroundClickTakeEffect(
            observation: staticFrame, before: staticFrame, after: realLocalFlip, at: center,
            stateChanged: false, windowButton: nil, windowActionConfirmed: false
        ))
        #expect(GlideScreen.didBackgroundClickTakeEffect(
            observation: staticFrame, before: staticFrame, after: realDistantFlip, at: center,
            stateChanged: false, windowButton: nil, windowActionConfirmed: false
        ))
        // Low-contrast local hover must still fail the dedicated threshold while drift matching remains strict.
        #expect(!GlideScreen.hasSubstantialLocalChange(staticFrame, subtleLocalHover, at: center))
        #expect(!GlideScreen.matches(staticFrame, subtleLocalHover, at: center))
        #expect(GlideScreen.hasSubstantialLocalChange(staticFrame, realLocalFlip, at: center))
    }

    @Test
    func controlStateIgnoresEmptyValueAndUnknownSelectionChurn() {
        let base = GlideAccessibility.ControlState(title: "全部播放", value: nil, isSelected: nil)
        let emptyValue = GlideAccessibility.ControlState(title: " 全部播放 ", value: "  ", isSelected: false)
        let unknownSelected = GlideAccessibility.ControlState(title: "全部播放", value: nil, isSelected: true)
        let deselected = GlideAccessibility.ControlState(title: "全部播放", value: nil, isSelected: false)
        let renamed = GlideAccessibility.ControlState(title: "暂停播放", value: nil, isSelected: nil)
        let valueChanged = GlideAccessibility.ControlState(title: "全部播放", value: "1", isSelected: nil)

        #expect(!GlideAccessibility.ControlState.hasMeaningfulChange(from: nil, to: renamed, role: "AXButton"))
        #expect(!GlideAccessibility.ControlState.hasMeaningfulChange(from: base, to: emptyValue, role: "AXButton"))
        #expect(!GlideAccessibility.ControlState.hasMeaningfulChange(from: base, to: unknownSelected, role: "AXUnknown"))
        #expect(!GlideAccessibility.ControlState.hasMeaningfulChange(from: unknownSelected, to: deselected, role: "AXTab"))
        #expect(GlideAccessibility.ControlState.hasMeaningfulChange(from: base, to: unknownSelected, role: "AXTab"))
        #expect(GlideAccessibility.ControlState.hasMeaningfulChange(from: base, to: renamed, role: "AXUnknown"))
        #expect(GlideAccessibility.ControlState.hasMeaningfulChange(from: base, to: valueChanged, role: "AXCheckBox"))
    }

    @Test
    func targetDriftAllowsBenignKeyRedrawWhileProtectingReviewAndDestructiveActions() {
        let prev = GlideTarget(pid: 9, label: "8", requiresReview: false, identity: 1, role: "AXButton")
        let redrawn = GlideTarget(pid: 9, label: "9", requiresReview: false, identity: 2, role: "AXButton")
        let escalated = GlideTarget(pid: 9, label: "9", requiresReview: true, identity: 2, role: "AXButton")
        let otherApp = GlideTarget(pid: 10, label: "8", requiresReview: false, identity: 2, role: "AXButton")
        let reviewPrev = GlideTarget(pid: 9, label: "关闭", requiresReview: true, identity: 1, windowButton: .close, role: "AXButton")
        let reviewRedrawn = GlideTarget(pid: 9, label: "关闭", requiresReview: true, identity: 2, windowButton: .close, role: "AXButton")
        let deletePrev = GlideTarget(pid: 9, label: "Delete", requiresReview: true, identity: 1, role: "AXButton")
        let deleteRedrawn = GlideTarget(pid: 9, label: "Delete", requiresReview: true, identity: 2, role: "AXButton")
        let searchField = GlideTarget(pid: 9, label: "搜索", requiresReview: false, identity: 1, role: "AXTextField")
        let driftedPay = GlideTarget(pid: 9, label: "确认支付", requiresReview: false, identity: 2, role: "AXButton")
        let driftedDelete = GlideTarget(pid: 9, label: "删除", requiresReview: false, identity: 2, role: "AXButton")
        let unlabeled = GlideTarget(pid: 9, label: "", requiresReview: false, identity: 1, role: "AXButton")

        #expect(GlideSession.targetMatchesAfterCheck(previous: prev, current: prev, action: .key(.enter), didConfirm: false))
        #expect(!GlideSession.targetMatchesAfterCheck(previous: prev, current: redrawn, action: .key(.enter), didConfirm: false))
        #expect(!GlideSession.targetMatchesAfterCheck(previous: prev, current: redrawn, action: .key(.space), didConfirm: false))
        #expect(GlideSession.targetMatchesAfterCheck(previous: prev, current: redrawn, action: .key(.tab), didConfirm: false))
        #expect(!GlideSession.targetMatchesAfterCheck(previous: searchField, current: driftedPay, action: .key(.enter), didConfirm: false))
        #expect(!GlideSession.targetMatchesAfterCheck(previous: searchField, current: driftedDelete, action: .key(.space), didConfirm: false))
        #expect(!GlideSession.targetMatchesAfterCheck(previous: searchField, current: driftedPay, action: .key(.tab), didConfirm: false))
        #expect(!GlideSession.targetMatchesAfterCheck(previous: unlabeled, current: driftedPay, action: .click(.zero, count: 1), didConfirm: false))
        #expect(!GlideSession.targetMatchesAfterCheck(previous: prev, current: escalated, action: .key(.enter), didConfirm: false))
        #expect(!GlideSession.targetMatchesAfterCheck(previous: prev, current: otherApp, action: .key(.enter), didConfirm: false))
        #expect(!GlideSession.targetMatchesAfterCheck(previous: prev, current: redrawn, action: .key(.close), didConfirm: false))
        #expect(!GlideSession.targetMatchesAfterCheck(previous: prev, current: redrawn, action: .key(.delete), didConfirm: false))
        #expect(!GlideSession.targetMatchesAfterCheck(previous: prev, current: redrawn, action: .key(.save), didConfirm: false))
        #expect(!GlideSession.targetMatchesAfterCheck(previous: prev, current: redrawn, action: .type("x"), didConfirm: false))
        #expect(!GlideSession.targetMatchesAfterCheck(previous: reviewPrev, current: reviewRedrawn, action: .click(.zero, count: 1), didConfirm: true))
        #expect(!GlideSession.targetMatchesAfterCheck(previous: deletePrev, current: deleteRedrawn, action: .click(.zero, count: 1), didConfirm: false))
        #expect(GlideSession.targetMatchesAfterCheck(previous: deletePrev, current: deleteRedrawn, action: .click(.zero, count: 1), didConfirm: true))
    }

    @Test
    func reResolveRequiresUniqueNearbyMatchWithSameIdentityFields() {
        let base = GlideAccessibility.ElementInfo(
            index: 1, role: "button", title: "全部播放", center: CGPoint(x: 300, y: 200),
            isSecure: false, pid: 42, axRole: "AXUnknown"
        )
        let movedSlightly = GlideAccessibility.ElementInfo(
            index: 4, role: "button", title: "全部播放", center: CGPoint(x: 320, y: 215),
            isSecure: false, pid: 42, axRole: "AXUnknown"
        )
        let movedTooFar = GlideAccessibility.ElementInfo(
            index: 5, role: "button", title: "全部播放", center: CGPoint(x: 380, y: 200),
            isSecure: false, pid: 42, axRole: "AXUnknown"
        )
        let duplicate = GlideAccessibility.ElementInfo(
            index: 6, role: "button", title: "全部播放", center: CGPoint(x: 310, y: 210),
            isSecure: false, pid: 42, axRole: "AXUnknown"
        )
        let wrongRole = GlideAccessibility.ElementInfo(
            index: 7, role: "btn", title: "全部播放", center: CGPoint(x: 302, y: 202),
            isSecure: false, pid: 42, axRole: "AXButton"
        )
        let secureCandidate = GlideAccessibility.ElementInfo(
            index: 8, role: "button", title: "全部播放", center: CGPoint(x: 300, y: 200),
            isSecure: true, pid: 42, axRole: "AXUnknown"
        )
        let untitled = GlideAccessibility.ElementInfo(
            index: 9, role: "field", title: "", center: CGPoint(x: 300, y: 200),
            isSecure: false, pid: 42, axRole: "AXTextField"
        )

        #expect(GlideAccessibility.matchingUniqueElement(previous: base, in: [movedSlightly])?.index == 4)
        #expect(GlideAccessibility.matchingUniqueElement(previous: base, in: [movedTooFar]) == nil)
        #expect(GlideAccessibility.matchingUniqueElement(previous: base, in: [movedSlightly, duplicate]) == nil)
        #expect(GlideAccessibility.matchingUniqueElement(previous: base, in: [wrongRole]) == nil)
        #expect(GlideAccessibility.matchingUniqueElement(previous: base, in: [secureCandidate]) == nil)
        #expect(GlideAccessibility.matchingUniqueElement(previous: untitled, in: [untitled]) == nil)
    }

    @Test
    func containsWindowNodeHandlesDeeplyNestedWebViewDescendants() {
        var parents: [Int: Int] = [:]
        for node in 1...16 {
            parents[node] = node - 1
        }
        #expect(GlideWindow.containsWindowNode(
            16,
            directRoots: { _ in [] },
            parentOf: { parents[$0] },
            matchesWindow: { $0 == 0 }
        ))
        #expect(!GlideWindow.containsWindowNode(
            16,
            directRoots: { _ in [] },
            parentOf: { parents[$0] },
            matchesWindow: { $0 == 999 }
        ))
    }

    @Test
    func directModeOnlyConfirmsHighImpactActionsAndSmartModeStillConfirmsClose() throws {
        let routineClick = try GlideStep.parse(#"["click","Open",false,20,20]"#)
        let narratedSendClick = try GlideStep.parse(#"["click","点击发送按钮",false,20,20]"#)
        let closeKey = try GlideStep.parse(#"["key","Close window",false,"cmd+w"]"#)
        let fillStep = try GlideStep.parse(#"["fill","Enter text",false,1,"abc"]"#)

        let plainClose = GlideTarget(
            pid: 1, label: "关闭", requiresReview: true, identity: 1,
            windowButton: .close, role: "AXButton", hasUnsavedChanges: false
        )
        let unsavedClose = GlideTarget(
            pid: 1, label: "关闭", requiresReview: true, identity: 1,
            windowButton: .close, role: "AXButton", hasUnsavedChanges: true
        )
        let unsavedWindow = GlideTarget(
            pid: 1, label: "未命名 — 已编辑", requiresReview: false, identity: 1,
            role: "AXWindow", hasUnsavedChanges: true
        )
        let minimizeTarget = GlideTarget(
            pid: 1, label: "最小化", requiresReview: false, identity: 2,
            windowButton: .minimize, role: "AXButton"
        )
        let playTarget = GlideTarget(pid: 1, label: "播放", requiresReview: false, identity: 3, role: "AXUnknown")
        let songRowWithSend = GlideTarget(pid: 1, label: "发送", requiresReview: false, identity: 4, role: "AXRow")
        let songTextWithSend = GlideTarget(pid: 1, label: "发送给你的歌", requiresReview: false, identity: 5, role: "AXStaticText")
        let songTitleButton = GlideTarget(pid: 1, label: "播放 发送给你的歌", requiresReview: false, identity: 6, role: "AXUnknown")
        let normalField = GlideTarget(pid: 1, label: "搜索", requiresReview: false, identity: 7, role: "AXTextField")
        let passwordField = GlideTarget(pid: 1, label: "密码", requiresReview: false, identity: 8, role: "AXTextField")
        let passwordsApp = GlideTarget(pid: 1, label: "Open", requiresReview: true, identity: 9, role: "AXButton", bundleID: "com.apple.passwords")
        let denyPermission = GlideTarget(pid: 1, label: "不允许", requiresReview: false, identity: 10, role: "AXButton")
        let displayButton = GlideTarget(pid: 1, label: "Display", requiresReview: false, identity: 11, role: "AXButton")
        let senderButton = GlideTarget(pid: 1, label: "Sender", requiresReview: false, identity: 12, role: "AXButton")
        let strikethrough = GlideTarget(pid: 1, label: "删除线", requiresReview: false, identity: 13, role: "AXButton")
        let resetZoom = GlideTarget(pid: 1, label: "重置缩放", requiresReview: false, identity: 14, role: "AXButton")
        let playSubscribe = GlideTarget(pid: 1, label: "Play $9.99 Subscribe", requiresReview: false, identity: 15, role: "AXButton")

        // Smart mode must always confirm window close buttons regardless of unsaved state.
        #expect(GlideSession.requiresConfirmation(mode: .smart, autoApproveSteps: false, target: plainClose, step: routineClick))
        #expect(GlideSession.requiresConfirmation(mode: .smart, autoApproveSteps: false, target: unsavedClose, step: routineClick))

        // Direct mode allows ordinary actions and clean closes without prompting.
        #expect(!GlideSession.requiresConfirmation(mode: .direct, autoApproveSteps: false, target: plainClose, step: routineClick))
        #expect(!GlideSession.requiresConfirmation(mode: .direct, autoApproveSteps: false, target: minimizeTarget, step: routineClick))
        #expect(!GlideSession.requiresConfirmation(mode: .direct, autoApproveSteps: false, target: playTarget, step: narratedSendClick))
        #expect(!GlideSession.requiresConfirmation(mode: .direct, autoApproveSteps: false, target: songRowWithSend, step: routineClick))
        #expect(!GlideSession.requiresConfirmation(mode: .direct, autoApproveSteps: false, target: songTextWithSend, step: routineClick))
        #expect(!GlideSession.requiresConfirmation(mode: .direct, autoApproveSteps: false, target: songTitleButton, step: routineClick))
        #expect(!GlideSession.requiresConfirmation(mode: .direct, autoApproveSteps: false, target: normalField, step: fillStep))
        #expect(!GlideSession.requiresConfirmation(mode: .direct, autoApproveSteps: false, target: denyPermission, step: routineClick))
        #expect(!GlideSession.requiresConfirmation(mode: .direct, autoApproveSteps: false, target: displayButton, step: routineClick))
        #expect(!GlideSession.requiresConfirmation(mode: .direct, autoApproveSteps: false, target: senderButton, step: routineClick))
        #expect(!GlideSession.requiresConfirmation(mode: .direct, autoApproveSteps: false, target: strikethrough, step: routineClick))
        #expect(!GlideSession.requiresConfirmation(mode: .direct, autoApproveSteps: false, target: resetZoom, step: routineClick))

        // Direct mode must confirm unsaved closes, save-sheet discard, payments, credentials, privacy grants, deletes, and sends.
        #expect(GlideSession.requiresConfirmation(mode: .direct, autoApproveSteps: false, target: playSubscribe, step: routineClick))
        #expect(GlideSession.requiresConfirmation(mode: .direct, autoApproveSteps: false, target: unsavedClose, step: routineClick))
        #expect(GlideSession.requiresConfirmation(mode: .direct, autoApproveSteps: false, target: unsavedWindow, step: closeKey))
        #expect(GlideSession.requiresConfirmation(mode: .direct, autoApproveSteps: false, target: passwordField, step: fillStep))
        #expect(GlideSession.requiresConfirmation(mode: .direct, autoApproveSteps: false, target: passwordsApp, step: routineClick))
        for label in ["不存储", "Don't Save", "支付", "立即购买", "Pay", "Checkout", "订阅", "验证码", "允许访问", "Allow", "删除", "移到废纸篓", "清空废纸篓", "Delete", "发送", "Send", "发布", "Post", "退出登录", "Sign Out", "重置", "格式化"] {
            let target = GlideTarget(pid: 1, label: label, requiresReview: false, identity: 20, role: "AXButton")
            #expect(
                GlideSession.requiresConfirmation(mode: .direct, autoApproveSteps: false, target: target, step: routineClick),
                "Expected direct-mode confirmation for label: \(label)"
            )
        }

        #expect(GlideStep.isEditedWindowTitle("未命名 — 已编辑"))
        #expect(GlideStep.isEditedWindowTitle("Notes.txt — Edited"))
        #expect(GlideStep.isEditedWindowTitle("Report - Edited"))
        #expect(!GlideStep.isEditedWindowTitle("Edited Notes"))
        #expect(!GlideStep.isEditedWindowTitle("下载"))
    }

    @Test
    @MainActor
    func blockedAppsRefuseBeforeCaptureAndMidSessionAndAllowNonBlockedApps() async {
        #expect(GlideSession.isBlocked(bundleIdentifier: "COM.APPLE.CALCULATOR", in: ["com.apple.calculator"]))
        #expect(GlideSession.isBlocked(bundleIdentifier: "  com.apple.Calculator ", in: ["  COM.APPLE.CALCULATOR"]))
        #expect(!GlideSession.isBlocked(bundleIdentifier: nil, in: ["com.apple.calculator"]))
        #expect(!GlideSession.isBlocked(bundleIdentifier: "", in: ["com.apple.calculator"]))
        #expect(!GlideSession.isBlocked(bundleIdentifier: "com.apple.finder", in: ["com.apple.calculator"]))

        var captures = 0
        var targetChecks = 0
        var performs = 0
        let blockedInitial = GlideSession(runtime: {
            GlideRuntime(
                capture: { captures += 1; return Data([1]) },
                plan: { _ in #"["done","Done",false]"# },
                target: { _ in
                    targetChecks += 1
                    return GlideTarget(pid: 1, label: "Open", requiresReview: false, identity: 1, bundleID: "com.apple.calculator")
                },
                perform: { _ in performs += 1 },
                targetBundleID: { "com.apple.Calculator" },
                finish: {},
                sleep: { _ in }
            )
        }, highlight: { _ in })
        blockedInitial.blockedBundleIdentifiers = ["com.apple.calculator"]
        blockedInitial.submit("Press 1")
        await blockedInitial.task?.value
        #expect(!blockedInitial.lastRunSucceeded)
        #expect(blockedInitial.message == GlideError.blockedApp.message)
        #expect(captures == 0 && targetChecks == 0 && performs == 0)

        var clickCaptures = 0
        var clickPerforms = 0
        let blockedClicks = GlideSession(runtime: {
            GlideRuntime(
                capture: { clickCaptures += 1; return Data([1]) },
                plan: { _ in #"["done","Done",false]"# },
                target: { _ in GlideTarget(pid: 1, label: "1", requiresReview: false, identity: 1, bundleID: "com.apple.calculator") },
                perform: { _ in clickPerforms += 1 },
                targetBundleID: { "com.apple.calculator" },
                finish: {},
                sleep: { _ in }
            )
        }, highlight: { _ in })
        blockedClicks.blockedBundleIdentifiers = ["com.apple.calculator"]
        blockedClicks.submit("点1", autoApproveSteps: false, clicks: GlideClickPlan("点1"))
        await blockedClicks.task?.value
        #expect(!blockedClicks.lastRunSucceeded)
        #expect(blockedClicks.message == GlideError.blockedApp.message)
        #expect(clickCaptures == 0 && clickPerforms == 0)

        var currentBundle = "com.apple.finder"
        var switchPerforms = 0
        var switchCaptures = 0
        let switchedMidSession = GlideSession(runtime: {
            GlideRuntime(
                capture: {
                    switchCaptures += 1
                    return Data([1])
                },
                plan: { _ in
                    switchCaptures == 1 ? #"["click","Open",false,20,20]"# : #"["click","After",false,20,20]"#
                },
                target: { _ in
                    GlideTarget(pid: 2, label: "Open", requiresReview: false, identity: 1, bundleID: currentBundle)
                },
                perform: { _ in
                    switchPerforms += 1
                    currentBundle = "com.apple.calculator"
                },
                targetBundleID: { currentBundle },
                finish: {},
                sleep: { _ in }
            )
        }, highlight: { _ in })
        switchedMidSession.blockedBundleIdentifiers = ["com.apple.calculator"]
        switchedMidSession.submit("Open and continue")
        await switchedMidSession.task?.value
        #expect(!switchedMidSession.lastRunSucceeded)
        #expect(switchedMidSession.message == GlideError.blockedApp.message)
        #expect(switchPerforms == 1 && switchCaptures == 1)

        var allowedPerforms = 0
        let allowed = GlideSession(runtime: {
            var step = 0
            return GlideRuntime(
                capture: { Data([1]) },
                plan: { _ in
                    defer { step += 1 }
                    return step == 0 ? #"["click","Open",false,20,20]"# : #"["done","Done",false]"#
                },
                target: { _ in GlideTarget(pid: 3, label: "Open", requiresReview: false, identity: 1, bundleID: "com.apple.finder") },
                perform: { _ in allowedPerforms += 1 },
                targetBundleID: { "com.apple.finder" },
                finish: {},
                sleep: { _ in }
            )
        }, highlight: { _ in })
        allowed.blockedBundleIdentifiers = ["com.apple.calculator"]
        allowed.submit("Open item")
        await allowed.task?.value
        #expect(allowed.lastRunSucceeded && allowedPerforms == 1)
    }

    @Test
    func editedStatusLabelMatchesOnlyEditedStates() {
        for label in ["已编辑", "Edited", "edited", "— 已编辑", "– 已编辑", "- 已编辑", "— Edited", "– Edited", "- Edited"] {
            #expect(GlideStep.isEditedStatusLabel(label), "Expected edited for \(label)")
        }
        for label in ["", "编辑", "Edit", "未编辑", "已保存", "Saved", "文稿操作"] {
            #expect(!GlideStep.isEditedStatusLabel(label), "Unexpected edited for \(label)")
        }
    }

    @Test @MainActor
    func postLaunchInitialCaptureRetriesTransientChangedError() async {
        var captureAttempts = 0
        var planCalls = 0
        let session = GlideSession(runtime: {
            GlideRuntime(
                capture: { Data([1]) },
                captureObservation: { _ in
                    captureAttempts += 1
                    if captureAttempts <= 2 {
                        throw GlideError.changed
                    }
                    return GlideObservation(jpeg: Data([1]), axContext: "ok", appName: "Finder", bundleID: "com.apple.finder")
                },
                plan: { _ in
                    planCalls += 1
                    return #"["done","Done",false]"#
                },
                target: { _ in GlideTarget(pid: 1, label: "Open", requiresReview: false, identity: 1) },
                perform: { _ in },
                finish: {},
                sleep: { _ in }
            )
        }, launch: { _ in true }, applications: {
            [GlideLaunchCommand.Application(names: ["finder"], bundleID: "com.apple.finder", pid: 1)]
        }, highlight: { _ in })
        session.submit("open finder and check")
        await session.task?.value
        #expect(session.lastRunSucceeded)
        #expect(captureAttempts == 3)
        #expect(planCalls == 1)
    }

    @Test
    func closedOutcomeConfirmsOffscreenInvalidWindowOnly() {
        let onScreen = [[kCGWindowIsOnscreen as String: true]]
        let offScreen = [[kCGWindowIsOnscreen as String: false]]
        let missingKey: [[String: Any]] = [[:]]

        #expect(GlideScreen.isClosedOutcome(appTerminated: true, windowInfo: nil, axWindowValid: { true }))
        #expect(!GlideScreen.isClosedOutcome(appTerminated: false, windowInfo: nil, axWindowValid: { false }))
        #expect(GlideScreen.isClosedOutcome(appTerminated: false, windowInfo: [], axWindowValid: { true }))
        #expect(!GlideScreen.isClosedOutcome(appTerminated: false, windowInfo: onScreen, axWindowValid: { false }))
        #expect(!GlideScreen.isClosedOutcome(appTerminated: false, windowInfo: offScreen, axWindowValid: { true }))
        #expect(GlideScreen.isClosedOutcome(appTerminated: false, windowInfo: offScreen, axWindowValid: { false }))
        #expect(GlideScreen.isClosedOutcome(appTerminated: false, windowInfo: missingKey, axWindowValid: { false }))
    }

    @Test @MainActor
    func waitForWindowActionPollsUntilConfirmedOrExhausted() async throws {
        var checks = 0
        var sleeps = 0
        let confirmed = try await GlideScreen.waitForWindowAction(
            attempts: 6,
            delay: .milliseconds(10),
            sleep: { _ in sleeps += 1 },
            check: {
                checks += 1
                return checks == 3
            }
        )
        #expect(confirmed && checks == 3 && sleeps == 3)

        checks = 0
        sleeps = 0
        let timedOut = try await GlideScreen.waitForWindowAction(
            attempts: 4,
            delay: .milliseconds(10),
            sleep: { _ in sleeps += 1 },
            check: {
                checks += 1
                return false
            }
        )
        #expect(!timedOut && checks == 4 && sleeps == 4)
    }
}
