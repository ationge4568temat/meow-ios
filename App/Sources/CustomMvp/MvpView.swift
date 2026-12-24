import Combine
import MeowModels
import SwiftData
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import os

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
                        .font(.subheadline.weight(.regular))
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
                isInputFocused.wrappedValue = false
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
    @State private var keyboardLift: CGFloat = 0
    @State private var safeAreaFrame: CGRect = .zero
    @State private var bottomCardsHeight: CGFloat = 270

    private var actualProfile: Profile? {
        profiles.first(where: \.isSelected) ?? profiles.first
    }

    private var isImportAreaVisible: Bool {
        actualProfile == nil || mvpManager.showInputArea
    }

    var body: some View {
        ZStack {
            MvpTheme.bgPrimary
                .ignoresSafeArea()

            GeometryReader { geometry in
                let viewportHeight = geometry.size.height
                let containerGlobalFrame = geometry.frame(in: .global)
                let isKeyboardActive = keyboardLift > 0
                let heroFitsAboveKeyboard = (viewportHeight - keyboardLift) >= 560

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 0) {
                        MvpHeaderBar(
                            mvpManager: mvpManager,
                            onExportLogs: { Task { await exportLogs() } },
                            exportingLogs: exportingLogs
                        )
                        .padding(.top, 12)
                        .zIndex(2)

                        Spacer(minLength: 20)

                        MvpStatusHero(appModel: appModel, activeProfile: actualProfile, mvpManager: mvpManager)
                            .scaleEffect(isKeyboardActive && !heroFitsAboveKeyboard ? 0.9 : 1.0)
                            .offset(y: isKeyboardActive ? (heroFitsAboveKeyboard ? -keyboardLift * 0.4 : -48) : 0)
                            .compositingGroup()
                            .opacity(isKeyboardActive && !heroFitsAboveKeyboard ? 0 : 1)
                            .allowsHitTesting(!isKeyboardActive || heroFitsAboveKeyboard)

                        Spacer(minLength: 24)

                        VStack(spacing: 16) {
                            MvpQuickInfoCards(appModel: appModel)
                            MvpProfileCard(
                                appModel: appModel,
                                activeProfile: actualProfile,
                                mvpManager: mvpManager,
                                isInputFocused: $isInputFocused
                            )
                        }
                        .padding(.bottom, 16)
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            proxy.size.height
                        } action: { newHeight in
                            bottomCardsHeight = newHeight
                        }
                        .geometryGroup()
                        .offset(y: -keyboardLift)
                        .zIndex(1)
                    }
                    .padding(.horizontal, 20)
                    .frame(maxWidth: 600)
                    .frame(minHeight: viewportHeight)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .background {
                        if isInputFocused || isKeyboardActive {
                            Color.clear
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    isInputFocused = false
                                }
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDisabled(isKeyboardActive)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 24, coordinateSpace: .local)
                        .onChanged { value in
                            let dy = value.translation.height
                            let dx = value.translation.width
                            if isInputFocused, dy > 36, abs(dy) > abs(dx) {
                                isInputFocused = false
                            }
                        }
                )
                .onChange(of: containerGlobalFrame, initial: true) { _, newValue in
                    safeAreaFrame = newValue
                }
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)

            if let toastMsg = mvpManager.toastMessage {
                buildToastOverlay(msg: toastMsg)
            }
        }
        .onReceive(
            NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)
        ) { notification in
            handleKeyboardFrameChange(notification)
        }
        .onReceive(
            NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)
        ) { notification in
            handleKeyboardWillHide(notification)
        }
        .onChange(of: isImportAreaVisible) { _, visible in
            if !visible {
                isInputFocused = false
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

    // MARK: - Keyboard Tracking

    private func handleKeyboardFrameChange(_ notification: Notification) {
        guard isImportAreaVisible,
              !showingLogExporter,
              let userInfo = notification.userInfo,
              let windowFrame = MvpKeyboardLayout.activeKeyboardWindowFrame(from: userInfo)
        else {
            return
        }

        let targetLift = MvpKeyboardLayout.computeLift(
            keyboardWindowFrame: windowFrame,
            safeAreaFrame: safeAreaFrame,
            cardsHeight: bottomCardsHeight
        )
        guard abs(targetLift - keyboardLift) > 0.5 else { return }

        withAnimation(MvpKeyboardLayout.animation(from: userInfo)) {
            keyboardLift = targetLift
        }
    }

    private func handleKeyboardWillHide(_ notification: Notification) {
        guard keyboardLift > 0 else { return }

        let animation = notification.userInfo.flatMap { MvpKeyboardLayout.animation(from: $0) }
        withAnimation(animation) {
            keyboardLift = 0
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

// MARK: - Keyboard Layout Helper

@MainActor
private enum MvpKeyboardLayout {
    static func activeKeyboardWindowFrame(from userInfo: [AnyHashable: Any]) -> CGRect? {
        guard let screenFrame = userInfo[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else {
            return nil
        }
        guard let keyWindow = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .compactMap(\.keyWindow)
            .first
        else {
            return screenFrame
        }
        // 顶层存在 Alert 或模态弹窗（如 5 连击密码框、日志导出面板）时，不带动底层页面
        guard keyWindow.windowLevel == .normal,
              keyWindow.rootViewController?.presentedViewController == nil
        else {
            return nil
        }
        return keyWindow.convert(screenFrame, from: nil)
    }

    static func computeLift(
        keyboardWindowFrame: CGRect,
        safeAreaFrame: CGRect,
        cardsHeight: CGFloat
    ) -> CGFloat {
        guard !safeAreaFrame.isEmpty else { return 0 }
        let overlap = safeAreaFrame.intersection(keyboardWindowFrame)
        // 仅响应贴近底部的键盘，忽略 iPad 拖至屏幕中上部的悬浮键盘
        guard !overlap.isNull,
              overlap.height > 0,
              overlap.maxY >= safeAreaFrame.maxY - 2
        else {
            return 0
        }
        // 保护上界：极端紧凑视口 + 超高三方键盘下不与顶部标题栏重叠
        let headerReservedHeight: CGFloat = 56
        let maxSafeLift = max(0, safeAreaFrame.height - cardsHeight - headerReservedHeight)
        return min(overlap.height, maxSafeLift)
    }

    static func animation(from userInfo: [AnyHashable: Any]) -> Animation? {
        let duration = (userInfo[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0.25
        guard duration > 0 else { return nil }

        let curveRaw = (userInfo[UIResponder.keyboardAnimationCurveUserInfoKey] as? Int) ?? 7
        switch curveRaw {
        case UIView.AnimationCurve.easeInOut.rawValue:
            return .easeInOut(duration: duration)
        case UIView.AnimationCurve.easeIn.rawValue:
            return .easeIn(duration: duration)
        case UIView.AnimationCurve.easeOut.rawValue:
            return .easeOut(duration: duration)
        case UIView.AnimationCurve.linear.rawValue:
            return .linear(duration: duration)
        default:
            return .interpolatingSpring(mass: 3, stiffness: 1000, damping: 500)
        }
    }
}
