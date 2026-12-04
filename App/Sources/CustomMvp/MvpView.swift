import MeowModels
import SwiftData
import SwiftUI
import UIKit
import UniformTypeIdentifiers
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
                    ZStack(alignment: .center) {
                        Image(systemName: "doc.plaintext")
                            .font(.subheadline)
                            .foregroundStyle(MvpTheme.textSecondary)
                            .opacity(exportingLogs ? 0 : 0.7)

                        ProgressView()
                            .progressViewStyle(.circular)
                            .scaleEffect(0.8) // 匹配 16pt 菊花 (20 * 0.8 = 16)，消除小数像素错位
                            .opacity(exportingLogs ? 1 : 0)
                    }
                    .animation(.easeInOut(duration: 0.2), value: exportingLogs)
                    .frame(width: 32, height: 36) // 宽度由 36 缩小至 32，使图标中心向右平移 2pt (距屏幕 36pt)，完美对齐下方卡片内按钮的右外边框！
                    .contentShape(Rectangle())
                })
                .buttonStyle(.plain)
                .disabled(exportingLogs)
            }
        }
        .frame(height: 36)
        .alert("切换高级模式", isPresented: $showingPasswordPrompt) {
            SecureField("输入密码", text: $passwordInput)
            Button("取消", role: .cancel) { }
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
                .id(statusTitle)   // 加上 id 使得文字变化时产生过渡动画而不是生硬变化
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
                iconName: "shield.fill",
                title: "防护",
                value: isStart ? "已开启" : "未开启",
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
                    .symbolRenderingMode(.hierarchical)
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
                        .symbolRenderingMode(.hierarchical)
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

@MainActor
struct MvpProfileCard: View {
    let appModel: AppModel
    let activeProfile: Profile?
    @Bindable var mvpManager: MvpManager

    @State private var urlInput: String = ""
    var isInputFocused: FocusState<Bool>.Binding

    private var versionDisplay: String {
        MvpVersionChecker.computeVersionString(
            yamlContent: activeProfile?.yamlContent,
            ruleProvidersSuffix: mvpManager.ruleProvidersVersionSuffix
        )
    }

    private var hasProfile: Bool {
        activeProfile != nil && !mvpManager.showInputArea
    }

    private var activeProfileTitle: String {
        let name = activeProfile?.name ?? ""
        return name.isEmpty ? "Block Ad" : name
    }

    private var updateDateStr: String {
        guard let date = activeProfile?.lastUpdated else { return "未知" }
        let timeStr = date.formatted(date: .omitted, time: .shortened)
        if Calendar.current.isDateInToday(date) {
            return "今天 \(timeStr)"
        } else if Calendar.current.isDateInYesterday(date) {
            return "昨天 \(timeStr)"
        } else {
            return date.formatted(.dateTime.month(.twoDigits).day(.twoDigits).hour().minute())
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            buildProfileHeader()

            Divider()
                .background(MvpTheme.borderColor)

            ZStack(alignment: .center) {
                buildLoadedState()
                    .opacity(hasProfile ? 1 : 0)
                    .allowsHitTesting(hasProfile)

                buildImportState()
                    .opacity(hasProfile ? 0 : 1)
                    .allowsHitTesting(!hasProfile)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(MvpTheme.cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(MvpTheme.cardBorder, lineWidth: 0.5)
        )
        .shadow(color: Color.black.opacity(0.02), radius: 12, x: 0, y: 3)
        .geometryGroup()
    }

    private func buildProfileHeader() -> some View {
        HStack(alignment: .center) {
            Label("配置文件", systemImage: "square.stack.3d.up")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(MvpTheme.textPrimary)

            Spacer()

            if hasProfile {
                Button(action: {
                    MvpView.log.info("Reset profile button tapped, expanding input area")
                    withAnimation(.snappy) {
                        mvpManager.showInputArea = true
                    }
                }, label: {
                    HStack(alignment: .center, spacing: 5) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.caption.weight(.medium))
                        Text("重置")
                            .font(.footnote.weight(.medium))
                    }
                    .foregroundStyle(MvpTheme.dangerText)
                    .padding(.leading, 8)
                    .padding(.trailing, 9) // 视觉补偿
                    .frame(height: 30)
                    .background(MvpTheme.dangerColor.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                })
                .buttonStyle(.plain)
            } else if activeProfile != nil {
                Button(action: {
                    MvpView.log.info("Collapse profile input button tapped")
                    isInputFocused.wrappedValue = false
                    withAnimation(.snappy) {
                        mvpManager.showInputArea = false
                    }
                }, label: {
                    HStack(alignment: .center, spacing: 5) {
                        Image(systemName: "chevron.up")
                            .font(.caption.weight(.medium))
                        Text("收起")
                            .font(.footnote.weight(.medium))
                    }
                    .foregroundStyle(MvpTheme.textSecondary)
                    .padding(.leading, 8)
                    .padding(.trailing, 9) // 视觉补偿
                    .frame(height: 30)
                    .background(MvpTheme.inactiveBadgeBg.opacity(0.35))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                })
                .buttonStyle(.plain)
            }
        }
        .frame(height: 30)
    }

    private func buildImportState() -> some View {
        VStack(spacing: 12) {
            TextField(
                "粘贴配置文件链接",
                text: $urlInput,
                prompt: Text("粘贴配置文件链接").foregroundStyle(MvpTheme.textSecondary)
            )
            .font(.footnote)
            .foregroundStyle(MvpTheme.textPrimary)
            .tint(MvpTheme.activeColor)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(.URL)
            // 左边距 14pt：文本起始位置距离左边框 14pt
            .padding(.leading, 14)
            // 右边距 38pt：刚好在 32pt 宽按钮(右边距 6pt)的左边缘(6 + 32 = 38)，文字到图标视觉间距精准保持 8pt 黄金呼吸感
            .padding(.trailing, 38)
            .padding(.vertical, 12)
            .focused(isInputFocused)
            .background(MvpTheme.inputBg)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(alignment: .trailing) {
                Button(action: {
                    if let pasted = UIPasteboard.general.string {
                        urlInput = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
                        MvpView.log.debug("Pasted URL into input from clipboard")
                    }
                }, label: {
                    Image(systemName: "doc.on.clipboard")
                        .font(.subheadline)
                        .foregroundStyle(MvpTheme.textSecondary)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                })
                .buttonStyle(.plain)
                // 32 宽按钮内置约 16 宽图标(半边留白 8pt)，外加 6pt 右边距：8 + 6 = 14pt，与文本左边距 14pt 绝对对称
                .padding(.trailing, 6)
            }

            MvpActionButton(
                title: "下载并导入",
                systemImage: "square.and.arrow.down.fill",
                isLoading: mvpManager.isImporting,
                isFullWidth: true,
                iconFont: .subheadline.weight(.medium)
            ) {
                MvpView.log.info("Download and import button tapped")
                Task {
                    await mvpManager.importConfig(url: urlInput, appModel: appModel)
                }
            }
        }
    }

    private func buildLoadedState() -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 12) {
                Text(activeProfileTitle)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(MvpTheme.textPrimary)
                    .lineLimit(1)
                    .frame(height: 22) // 锁定 22pt 槽位高(默认行高21+1)，使整体高度自然达到 76pt (22+12+18+6+18=76)，在外层 98pt 容器居中时留白精确为 11.0pt 整数，消除 0.5pt 亚像素渲染

                VStack(alignment: .leading, spacing: 6) {
                    Text("更新于：\(updateDateStr)")
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(MvpTheme.textSecondary)
                        .lineLimit(1)
                        
                    Text(versionDisplay)
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(MvpTheme.textSecondary)
                        .lineLimit(1)
                        .id(versionDisplay)
                }
            }

            Spacer()

            MvpActionButton(
                title: "同步",
                systemImage: "arrow.triangle.2.circlepath",
                isLoading: mvpManager.isUpdating,
                iconFont: .system(size: 12, weight: .medium),
                textFont: .system(size: 15, weight: .medium),
                progressScale: 0.7, // 匹配 14pt 菊花 (20 * 0.7 = 14)，置于 16 槽位中完美整数边距
                iconSlotSize: 16,
                spacing: 5,
                // 光学平衡：左侧 16pt 槽位内置 12pt 镂空图标(留白感+2pt)，右侧为实体文字笔画，故微调为 leading: 15, trailing: 17 抹平 2pt 光学差
                leadingPadding: 15,
                trailingPadding: 16 // 16pt 即可
            ) {
                if let profile = activeProfile {
                    MvpView.log.info("Update subscription button tapped for profile: \(profile.name, privacy: .public)")
                    Task {
                        await mvpManager.updateSubscription(appModel: appModel, activeProfile: profile)
                    }
                }
            }
        }
    }
}

// MARK: - Main MvpView

@MainActor
struct MvpView: View {
    static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "meow-ios", category: "mvp-ui")

    @Environment(AppModel.self) private var appModel
    @Environment(\.scenePhase) private var scenePhase
    @Query private var profiles: [Profile]

    @State private var mvpManager = MvpManager.shared

    @State private var logExportDocument: MvpLogExportDocument?
    @State private var showingLogExporter = false
    @State private var exportingLogs = false

    @FocusState private var isInputFocused: Bool

    private var actualProfile: Profile? {
        profiles.first(where: \.isSelected) ?? profiles.first
    }

    var body: some View {
        ZStack {
            MvpTheme.bgPrimary
                .ignoresSafeArea()

            GeometryReader { geometry in
                ScrollView(.vertical, showsIndicators: false) {
                    ScrollViewReader { scrollProxy in
                        VStack(spacing: 0) {
                            MvpHeaderBar(
                                mvpManager: mvpManager,
                                onExportLogs: { Task { await exportLogs() } },
                                exportingLogs: exportingLogs
                            )
                            .padding(.top, 12)

                            Spacer(minLength: 20)

                            MvpStatusHero(appModel: appModel, activeProfile: actualProfile, mvpManager: mvpManager)

                            Spacer(minLength: 24)

                            VStack(spacing: 16) {
                                MvpQuickInfoCards(appModel: appModel)
                                MvpProfileCard(
                                    appModel: appModel,
                                    activeProfile: actualProfile,
                                    mvpManager: mvpManager,
                                    isInputFocused: $isInputFocused
                                )
                                .id("ProfileCard")
                            }
                            .padding(.bottom, 16)
                            .geometryGroup()
                        }
                        .padding(.horizontal, 20)
                        .frame(maxWidth: 600)
                        .frame(minHeight: geometry.size.height)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .onChange(of: isInputFocused) { _, isFocused in
                            if isFocused {
                                Task { @MainActor in
                                    // Delay slightly to let the keyboard safe area update
                                    try? await Task.sleep(for: .milliseconds(200))
                                    withAnimation(.easeOut(duration: 0.3)) {
                                        scrollProxy.scrollTo("ProfileCard", anchor: .bottom)
                                    }
                                }
                            }
                        }
                    }
                }
                .scrollDismissesKeyboard(.interactively)
            }

            if let toastMsg = mvpManager.toastMessage {
                buildToastOverlay(msg: toastMsg)
            }
        }
        .preferredColorScheme(.light)
        .task(id: actualProfile?.id) {
            MvpView.log.info(
                "MvpView task loaded with profile: \(actualProfile?.name ?? "nil", privacy: .public), syncing config..."
            )
            MvpVersionConfigManager.shared.loadFromStorage(fallbackUrl: actualProfile?.url)
            if let url = actualProfile?.url, !url.isEmpty {
                MvpVersionConfigManager.shared.saveApiBaseUrl(from: url)
            }
            Task { await MvpVersionConfigManager.shared.syncFromRemoteIfNeeded() }
            await mvpManager.checkAutoUpdate(appModel: appModel, activeProfile: actualProfile)
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                MvpView.log.info("ScenePhase became active, syncing version config and checking auto-update...")
                Task { await MvpVersionConfigManager.shared.syncFromRemoteIfNeeded() }
                Task { await mvpManager.checkAutoUpdate(appModel: appModel, activeProfile: actualProfile) }
            }
        }
        .onChange(of: appModel.vpnManager.stage) { _, stage in
            if stage == .connected {
                mvpManager.schedulePostConnectVerification(
                    appModel: appModel,
                    activeProfile: actualProfile,
                    delay: .milliseconds(600)
                )
            } else {
                mvpManager.cancelPostConnectVerification()
            }
        }
        .onAppear {
            if appModel.vpnManager.stage == .connected {
                mvpManager.schedulePostConnectVerification(
                    appModel: appModel,
                    activeProfile: actualProfile,
                    delay: .zero
                )
            }
        }
        .modifier(
            MvpVersionAlertModifier(
                appModel: appModel,
                activeProfile: actualProfile,
                mvpManager: mvpManager
            )
        )
        .fileExporter(
            isPresented: $showingLogExporter,
            document: logExportDocument,
            contentType: .plainText,
            defaultFilename: "blockad-log-\(logTimestamp).log",
            onCompletion: { _ in
                logExportDocument = nil
            }
        )
    }

    private func buildToastOverlay(msg: String) -> some View {
        VStack {
            Spacer()
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: toastIconName(for: mvpManager.toastType))
                    .foregroundStyle(.white)
                    .font(.footnote.weight(.medium))
                Text(msg)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(MvpTheme.toastBg)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .shadow(color: Color.black.opacity(0.15), radius: 8, x: 0, y: 4)
            .padding(.bottom, 24)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
        .animation(.snappy, value: msg)
    }

    private func toastIconName(for type: MvpToastType) -> String {
        switch type {
        case .info: "info.circle.fill"
        case .success: "checkmark.circle.fill"
        case .error: "xmark.octagon.fill"
        case .warning: "exclamationmark.triangle.fill"
        }
    }

    // MARK: - Log Export

    private var logTimestamp: String {
        Date.now.formatted(
            .dateTime
                .year()
                .month(.twoDigits)
                .day(.twoDigits)
                .hour(.twoDigits(amPM: .omitted))
                .minute(.twoDigits)
                .second(.twoDigits)
        ).filter { $0.isNumber }
    }

    private func exportLogs() async {
        exportingLogs = true
        defer { exportingLogs = false }
        let text = await MvpLogExporter.collectCombinedLogs()
        logExportDocument = MvpLogExportDocument(text: text)
        showingLogExporter = true
        Self.log.info("Log export document presented.")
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

fileprivate extension View {
    func applyMvpPrimaryButtonStyle() -> some View {
        self.buttonStyle(MvpPrimaryButtonStyle())
    }
}
