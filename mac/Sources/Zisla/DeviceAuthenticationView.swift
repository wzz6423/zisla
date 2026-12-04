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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
                if let session = lock.cameraPreviewSession {
                    CameraPreview(session: session)
                        .frame(width: 232, height: 130)
                        .clipShape(.rect(cornerRadius: 10))
                        .overlay(alignment: .top) {
                            Capsule()
                                .fill(Color.accentColor)
                                .frame(width: 56, height: 3)
                                .offset(x: prompt.pose == .left ? -60 : prompt.pose == .right ? 60 : 0, y: 8)
                                .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: prompt)
                        }
                        .accessibilityHidden(true)
                }
                ProgressView(value: lock.cameraProgress)
                    .frame(width: 232)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: lock.cameraProgress)
                    .accessibilityLabel(AppLocalization.string("登记本机人脸", locale: locale))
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

            if lock.isBusy {
                HStack(spacing: 8) {
                    if lock.status == .systemPrompt { ProgressView().controlSize(.small) }
                    Button(AppLocalization.string("取消", locale: locale), action: lock.cancel)
                }
            } else if enrollment {
                if lock.isFaceEnrolled {
                    AppLocalizedText("人脸登记完成")
                } else {
                    Button(AppLocalization.string("登记本机人脸", locale: locale), action: lock.enrollFace)
                        .buttonStyle(.borderedProminent)
                }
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
        .frame(width: 398, height: 360)
    }
}
