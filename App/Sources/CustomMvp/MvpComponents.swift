import MeowModels
import SwiftUI
import os

@MainActor
struct MvpHeaderBar: View {
    let mvpManager: MvpManager
    let onExportLogs: () -> Void
    let exportingLogs: Bool

    // Tap counter for 5-tap easter egg to switch back to full meow-ios mode
    @State private var minimalTapCount: Int = 0
    @State private var lastTapTime: Date?
    @State private var showingPasswordPrompt = false
    @State private var passwordInput = ""

    var body: some View {
        ZStack(alignment: .center) {
            // Centered Title with tap gesture
            Text("Block Ad")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(MvpTheme.textPrimary)
                .frame(height: 36)
                .contentShape(Rectangle())
                .onTapGesture {
                    handleMinimalTap()
                }

            HStack {
                Spacer()

                Button(action: {
                    onExportLogs()
                }, label: {
                    Image(systemName: "doc.plaintext")
                        .font(.subheadline.weight(.regular))
                        .symbolRenderingMode(.monochrome)
                        .foregroundStyle(MvpTheme.textMuted)
                        .opacity(exportingLogs ? 0 : 1)
                        .overlay {
                            ProgressView()
                                .progressViewStyle(.circular)
                                .scaleEffect(0.8) // 匹配 16pt 菊花 (20 * 0.8 = 16)，消除小数像素错位
                                .opacity(exportingLogs ? 1 : 0)
                        }
                        .animation(.easeInOut(duration: 0.2), value: exportingLogs)
                        .frame(width: 36, height: 36, alignment: .trailing)
                        .padding(.trailing, 8)
                        .contentShape(Rectangle())
                })
                .buttonStyle(.plain)
                .disabled(exportingLogs)
                .padding(.trailing, -8) // 向右外扩 8pt 点击热区至 44×36，同时保持图标视觉右边缘对齐下方卡片 20pt 外右边界
            }
        }
        .frame(height: 36)
        .alert("切换高级模式", isPresented: $showingPasswordPrompt) {
            SecureField("密码", text: $passwordInput)
            Button("取消", role: .cancel) {}
            Button("确认") {
                if passwordInput == "fkad666" {
                    MvpView.log.info("Minimal header 5-tap gesture authenticated: switching to full meow-ios mode")
                    withAnimation(.snappy) {
                        mvpManager.isMvpMode = false
                    }
                    mvpManager.showToast("已切换高级模式", type: .info)
                } else {
                    MvpView.log.info("Minimal header 5-tap gesture password incorrect")
                    mvpManager.showToast("密码错误", type: .error)
                }
            }
        } message: {
            Text("此功能或导致无法联网，需验证密码。")
        }
    }

    private func handleMinimalTap() {
        let now = Date()
        if let last = lastTapTime, now.timeIntervalSince(last) > 2.0 {
            minimalTapCount = 0
        }
        lastTapTime = now
        minimalTapCount += 1

        if minimalTapCount >= 5 {
            minimalTapCount = 0
            passwordInput = ""
            showingPasswordPrompt = true
        }
    }
}

@MainActor
struct MvpToggleSwitch: View {
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        ZStack {
            // Track
            Capsule()
                .fill(isOn ? MvpTheme.activeColor : MvpTheme.inactiveGray)
                .frame(width: 130, height: 56)
                .animation(.timingCurve(0.645, 0.045, 0.355, 1.0, duration: 0.35), value: isOn)

            // Thumb
            ZStack {
                Circle()
                    .fill(Color.white)
                    .frame(width: 86, height: 86)
                    .shadow(color: Color.black.opacity(0.12), radius: 12, x: 0, y: 4)
                    .shadow(color: Color.black.opacity(0.04), radius: 4, x: 0, y: 1)

                // Active Checkmark
                Image(systemName: "checkmark")
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(MvpTheme.activeColor)
                    .frame(width: 38, height: 38)
                    .scaleEffect(isOn ? 1.0 : 0.5)
                    .opacity(isOn ? 1.0 : 0.0)

                // Inactive Circle
                Circle()
                    .strokeBorder(MvpTheme.inactiveGray, lineWidth: 4.5)
                    .frame(width: 28, height: 28)
                    .scaleEffect(isOn ? 0.5 : 1.0)
                    .opacity(isOn ? 0.0 : 1.0)
            }
            .frame(width: 86, height: 86)
            .offset(x: isOn ? 37 : -37)
            .animation(.spring(duration: 0.35, bounce: 0.25), value: isOn)
        }
        .frame(width: 160, height: 86)
        .padding(.vertical, 24)
        .sensoryFeedback(.impact, trigger: isOn)
        .onTapGesture {
            MvpView.log.info("Toggle switch tapped (current isOn: \(isOn, privacy: .public))")
            action()
        }
    }
}

@MainActor
struct MvpStatusHero: View {
    let appModel: AppModel
    let activeProfile: Profile?
    let mvpManager: MvpManager

    private var isSwitchOn: Bool {
        switch appModel.vpnManager.stage {
        case .connected, .connecting, .preparing: return true
        default: return false
        }
    }

    private var statusTitle: String {
        switch appModel.vpnManager.stage {
        case .connected: return "防护已开启"
        case .connecting, .preparing: return "防护启动中"
        default: return "防护已暂停"
        }
    }

    private var statusSubtitle: String {
        switch appModel.vpnManager.stage {
        case .connected: return "防护运行中 · 智能拦截与防跟踪"
        case .connecting, .preparing: return "正在启动防护服务..."
        default: return "点击上方按钮开启防护"
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            MvpToggleSwitch(isOn: isSwitchOn) {
                mvpManager.toggleConnection(appModel: appModel, activeProfile: activeProfile)
            }

            Text(statusTitle)
                .font(.title2.weight(.bold))
                .foregroundStyle(MvpTheme.textPrimary)
                .lineLimit(1)
                .frame(height: 28) // 锁定槽位高度，防止不同文本度量或设备宽度下换行导致页面抖动
                .id(statusTitle) // 加上 id 使得文字变化时产生过渡动画而不是生硬变化
                .transition(.opacity)
                .animation(.easeInOut(duration: 0.2), value: appModel.vpnManager.stage)

            Text(statusSubtitle)
                .font(.footnote.weight(.medium))
                .foregroundStyle(MvpTheme.textSecondary)
                .lineLimit(1)
                .frame(height: 20) // 锁定槽位高度
                .id(statusSubtitle)
                .transition(.opacity)
                .animation(.easeInOut(duration: 0.2), value: appModel.vpnManager.stage)
        }
        // 锁定容器满宽，避免副标题文案长短变化导致 VStack 宽度伸缩，配合 geometryGroup 时引起开关轨道水平抖动
        .frame(maxWidth: .infinity)
        .geometryGroup()
    }
}

@MainActor
struct MvpQuickInfoCards: View {
    let appModel: AppModel

    private var isStart: Bool {
        appModel.vpnManager.stage == .connected
    }

    private var coreStatusText: String {
        switch appModel.vpnManager.stage {
        case .connected: return "正常"
        case .connecting, .preparing: return "启动中"
        default: return "停用"
        }
    }

    var body: some View {
        HStack(spacing: 16) {
            buildInfoItem(
                iconName: isStart ? "checkmark.shield" : "shield",
                title: "防护",
                value: isStart ? "已生效" : "未生效",
                isActive: isStart
            )

            buildInfoItem(
                iconName: "cpu",
                title: "引擎",
                value: coreStatusText,
                isActive: isStart
            )
        }
    }

    private func buildInfoItem(iconName: String, title: String, value: String, isActive: Bool) -> some View {
        let bgFill = isActive ? MvpTheme.activeColor.opacity(0.12) : MvpTheme.inactiveBadgeBg.opacity(0.6)
        let iconColor = isActive ? MvpTheme.activeColor : MvpTheme.textSecondary

        return HStack(alignment: .center, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(bgFill)
                    .frame(width: 32, height: 32)

                Image(systemName: iconName)
                    .font(.subheadline.weight(.semibold))
                    .symbolRenderingMode(.monochrome)
                    .foregroundStyle(iconColor)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(MvpTheme.textSecondary)

                Text(value)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(MvpTheme.textPrimary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(MvpTheme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(MvpTheme.cardBorder, lineWidth: 0.5)
        )
        // 卡片整体（背景、边框、32×32 图标底框、SF Symbol 与文字）合成为单张 Metal 纹理，置于 shadow 之前避免裁切阴影
        .drawingGroup()
        .shadow(color: Color.black.opacity(0.02), radius: 12, x: 0, y: 3)
        .geometryGroup()
    }
}

@MainActor
struct MvpActionButton: View {
    let title: String
    let systemImage: String
    let isLoading: Bool
    var isFullWidth: Bool = false
    var iconFont: Font = .subheadline.weight(.medium)
    var textFont: Font = .subheadline.weight(.medium)
    var progressScale: CGFloat = 0.8 // 默认匹配 16pt 菊花 (20 * 0.8 = 16)，置于 18 槽位中上下左右各留 1pt，完美整数对齐
    var iconSlotSize: CGFloat = 18 // 固定图标与菊花对齐槽位，确保中心点绝对重合
    var spacing: CGFloat = 6
    var leadingPadding: CGFloat = 16 // 默认水平边距 16pt，支持自定义实现微观光学平衡
    var trailingPadding: CGFloat = 16
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: spacing) {
                ZStack(alignment: .center) {
                    Image(systemName: systemImage)
                        .font(iconFont)
                        .symbolRenderingMode(.monochrome)
                        .opacity(isLoading ? 0 : 1)

                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(.white)
                        .scaleEffect(progressScale)
                        .opacity(isLoading ? 1 : 0)
                }
                .frame(width: iconSlotSize, height: iconSlotSize)
                .animation(.easeInOut(duration: 0.2), value: isLoading)

                Text(title)
                    .font(textFont)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: isFullWidth ? .infinity : nil)
            .padding(.leading, isFullWidth ? 0 : leadingPadding)
            .padding(.trailing, isFullWidth ? 0 : trailingPadding)
            .padding(.vertical, isFullWidth ? 12 : 10)
        }
        .applyMvpPrimaryButtonStyle()
        .disabled(isLoading)
    }
}

// MARK: - Modifiers

private struct MvpPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(MvpTheme.activeColor)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .shadow(color: MvpTheme.activeColor.opacity(0.2), radius: 12, x: 0, y: configuration.isPressed ? 2 : 4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .opacity(configuration.isPressed ? 0.9 : 1.0)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

private extension View {
    func applyMvpPrimaryButtonStyle() -> some View {
        buttonStyle(MvpPrimaryButtonStyle())
    }
}

