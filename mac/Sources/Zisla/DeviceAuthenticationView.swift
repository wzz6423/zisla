import SwiftUI
import ZislaCore
import ZislaKit

struct DeviceAuthenticationView: View {
    @ObservedObject var lock: DeviceAuthenticationLock
    let enrollment: Bool
    let showsTouchID: Bool
    var application: LockedApplication?
    var onAuthenticateApplication: (() -> Void)?

    @Environment(\.locale) private var locale
    var body: some View {
        VStack(spacing: 10) {
            Label {
                AppLocalizedText(enrollment ? "登记本机人脸" : application == nil ? "Zisla 内容已锁定" : "解锁应用")
                    .font(.headline)
            } icon: {
                Image(systemName: enrollment ? "person.crop.rectangle" : "lock.fill")
                    .foregroundStyle(.secondary)
            }
            if let application {
                Text(application.name)
                    .lineLimit(2)
                    .textSelection(.enabled)
            }

            if case let .cameraPrompt(prompt) = lock.status {
                FaceEnrollmentPreview(lock: lock, prompt: prompt)
                    .frame(width: 336, height: 336)
                    .accessibilityHidden(true)
                AppLocalizedText(prompt.instruction)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                AppLocalizedText(
                    enrollment
                        ? "跟随提示转头、闭眼和睁眼。系统会先验证设备所有者。"
                        : application == nil ? "可在 macOS 提示中选择输入登录密码。" : "系统验证支持 Mac 登录密码、Touch ID 或 Apple Watch，以 macOS 提供的方式为准。"
                )
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            }

            if case let .failed(message) = lock.status {
                AppLocalizedText(message)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            if enrollment {
                Picker(AppLocalization.string("录入外观", locale: locale), selection: $lock.enrollmentAppearance) {
                    ForEach(FaceAppearance.allCases) { appearance in
                        AppLocalizedText(appearance.title).tag(appearance)
                    }
                }
                .disabled(lock.isBusy)
                .frame(maxWidth: 340)
            }
            Toggle(AppLocalization.string("语音动作提示", locale: locale), isOn: $lock.voiceGuidanceEnabled)
                .toggleStyle(.switch)
                .fixedSize()

            if lock.isBusy {
                HStack(spacing: 8) {
                    if lock.status == .systemPrompt { ProgressView().controlSize(.small) }
                    Button(AppLocalization.string("取消", locale: locale), action: lock.cancel)
                }
            } else if enrollment {
                if lock.enrolledAppearances.contains(lock.enrollmentAppearance) {
                    AppLocalizedText("人脸登记完成")
                }
                Button(AppLocalization.string("登记本机人脸", locale: locale), action: lock.enrollFace)
                    .buttonStyle(.borderedProminent)
            } else if let application {
                Button(AppLocalization.string(application.method.title, locale: locale)) {
                    onAuthenticateApplication?()
                }
                .buttonStyle(.borderedProminent)
            } else {
                VStack(spacing: 8) {
                    Button(AppLocalization.string("Mac 登录密码", locale: locale)) {
                        lock.unlock(using: .deviceOwner)
                    }
                    .buttonStyle(.borderedProminent)
                    if showsTouchID {
                        Button("Touch ID") { lock.unlock(using: .touchID) }
                    }
                    if lock.isFaceEnrolled {
                        Button(AppLocalization.string("摄像头校验", locale: locale), action: lock.unlockWithCamera)
                    }
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .frame(width: Self.windowSize(enrollment: enrollment).width, height: Self.windowSize(enrollment: enrollment).height)
    }

    static func windowSize(enrollment: Bool) -> CGSize {
        CGSize(width: enrollment ? 560 : 520, height: enrollment ? 680 : 620)
    }

}

private struct FaceEnrollmentPreview: View {
    @ObservedObject var lock: DeviceAuthenticationLock
    let prompt: FaceChallenge.Prompt
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let session = lock.cameraPreviewSession {
                CameraPreview(session: session)
                    .frame(width: 280, height: 280)
                    .clipShape(Circle())
            }
            ForEach(0..<48, id: \.self) { segment in
                let completed = Double(segment + 1) / 48 <= lock.cameraProgress
                let direction = prompt.pose == .left ? 36 : prompt.pose == .right ? 12 : 0
                let active = abs(segment - direction) <= 3 || (direction == 0 && segment >= 45)
                Capsule()
                    .fill(completed ? Color.green : active ? Color.accentColor : Color.secondary.opacity(0.25))
                    .frame(width: 4, height: completed ? 18 : 12)
                    .offset(y: -158)
                    .rotationEffect(.degrees(Double(segment) * 7.5))
            }
            Image(systemName: "faceid")
                .font(.system(size: 92, weight: .ultraLight))
                .foregroundStyle(.white.opacity(0.65))
                .rotation3DEffect(.degrees(lock.observedPose == .left ? -25 : lock.observedPose == .right ? 25 : 0),
                                  axis: (x: 0, y: 1, z: 0))
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: lock.cameraProgress)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: lock.observedPose)
    }
}
