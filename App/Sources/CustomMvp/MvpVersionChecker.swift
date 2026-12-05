import Foundation
import MeowModels
import SwiftUI
import os

enum MvpVersionMatchType: String, Codable, Sendable, Equatable {
    case regex
    case prefix
    case exact

    init(from decoder: Decoder) throws {
        let raw = try? decoder.singleValueContainer().decode(String.self)
        switch raw?.lowercased() {
        case "regex":
            self = .regex
        case "prefix":
            self = .prefix
        default:
            self = .exact
        }
    }
}

enum MvpVersionActionType: String, Codable, Sendable, Equatable {
    case openUrl = "open_url"
    case updateSubscription = "update_subscription"

    init(from decoder: Decoder) throws {
        let raw = try? decoder.singleValueContainer().decode(String.self)
        switch raw?.lowercased() {
        case "update_subscription":
            self = .updateSubscription
        default:
            self = .openUrl
        }
    }
}

struct MvpVersionRule: Codable, Sendable, Equatable, Identifiable {
    let id: String
    let matchType: MvpVersionMatchType
    let pattern: String
    let title: String
    let message: String
    let actionButtonText: String
    let targetUrl: String?
    let actionType: MvpVersionActionType

    enum CodingKeys: String, CodingKey {
        case id
        case matchType = "match_type"
        case pattern
        case title
        case message
        case actionButtonText = "action_button_text"
        case targetUrl = "target_url"
        case actionType = "action_type"
    }

    init(
        id: String,
        matchType: MvpVersionMatchType,
        pattern: String,
        title: String,
        message: String,
        actionButtonText: String,
        targetUrl: String?,
        actionType: MvpVersionActionType = .openUrl
    ) {
        self.id = id
        self.matchType = matchType
        self.pattern = pattern
        self.title = title
        self.message = message
        self.actionButtonText = actionButtonText
        self.targetUrl = targetUrl
        self.actionType = actionType
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? ""
        matchType = try container.decodeIfPresent(MvpVersionMatchType.self, forKey: .matchType) ?? .exact
        pattern = try container.decodeIfPresent(String.self, forKey: .pattern) ?? ""
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? "提示"
        message = try container.decodeIfPresent(String.self, forKey: .message) ?? ""
        actionButtonText = try container.decodeIfPresent(String.self, forKey: .actionButtonText) ?? "确定"
        targetUrl = try container.decodeIfPresent(String.self, forKey: .targetUrl)
        actionType = try container.decodeIfPresent(MvpVersionActionType.self, forKey: .actionType) ?? .openUrl
    }

    func matches(_ cleanVersion: String) -> Bool {
        switch matchType {
        case .exact:
            return cleanVersion == pattern
        case .prefix:
            return cleanVersion.hasPrefix(pattern)
        case .regex:
            guard !pattern.isEmpty,
                  let regex = try? NSRegularExpression(pattern: pattern)
            else {
                return false
            }
            let range = NSRange(cleanVersion.startIndex..., in: cleanVersion)
            return regex.firstMatch(in: cleanVersion, range: range) != nil
        }
    }
}

enum MvpVersionCheckStatus: Sendable, Equatable {
    case ready
    case loading
    case incompleteRules
    case intercepted(MvpVersionRule)
}

struct MvpVersionCheckResult: Sendable, Equatable {
    let status: MvpVersionCheckStatus
    let cleanVersion: String
}

enum MvpVersionChecker: Sendable {
    static let loadingText = "版本获取中..."

    /// 解析 YAML 中顶层 `rules:` 下的规则条数
    static func parseRuleCount(from yaml: String?) -> Int? {
        guard let yaml, !yaml.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        var count = 0
        var inRules = false
        yaml.enumerateLines { line, stop in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("rules:") {
                inRules = true
            } else if inRules {
                if trimmed.hasPrefix("-") {
                    count += 1
                } else if !trimmed.isEmpty, !trimmed.hasPrefix("#") {
                    stop = true
                }
            }
        }
        return count
    }

    /// 统一拼装版本文本：例如 "版本：v24.989.5.4.9" 或 "版本获取中..."
    static func computeVersionString(yamlContent: String?, ruleProvidersSuffix: String) -> String {
        guard let rulesCount = parseRuleCount(from: yamlContent) else {
            return loadingText
        }
        return "版本：v\(rulesCount)\(ruleProvidersSuffix)"
    }

    /// 剔除 "版本：" 与 "v"/"V" 前缀
    static func cleanVersion(_ raw: String) -> String {
        var version = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if version.hasPrefix("版本：") {
            version = String(version.dropFirst("版本：".count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if version.hasPrefix("v") || version.hasPrefix("V") {
            version = String(version.dropFirst())
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return version
    }

    /// 按固定顺序判定版本健康度：
    /// 1. 空值或加载中 -> .loading
    /// 2. 顺序匹配异常拦截规则 -> .intercepted(rule)
    /// 3. 动态变长零段检查（任一段为 0，即存在子规则拉取失败回退为 0）-> .incompleteRules
    /// 4. 其余正常放行 -> .ready
    static func check(_ rawVersionText: String, rules: [MvpVersionRule]) -> MvpVersionCheckResult {
        if rawVersionText.isEmpty || rawVersionText.contains("版本获取中") {
            return MvpVersionCheckResult(status: .loading, cleanVersion: "")
        }

        let cleaned = cleanVersion(rawVersionText)

        if let matchedRule = rules.first(where: { $0.matches(cleaned) }) {
            return MvpVersionCheckResult(status: .intercepted(matchedRule), cleanVersion: cleaned)
        }

        let hasZeroSegment = cleaned.split(separator: ".").contains { segment in
            Int(segment.trimmingCharacters(in: .whitespaces)) == 0
        }
        if hasZeroSegment {
            return MvpVersionCheckResult(status: .incompleteRules, cleanVersion: cleaned)
        }

        return MvpVersionCheckResult(status: .ready, cleanVersion: cleaned)
    }
}

@MainActor
final class MvpVersionConfigManager {
    static let shared = MvpVersionConfigManager()

    private static let log = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "meow-ios",
        category: "mvp-version-config"
    )

    private static let storageKey = "custom_mvp_version_config"
    private static let lastSyncTimeKey = "custom_mvp_version_config_last_sync"
    private static let apiBaseUrlKey = "custom_mvp_api_base_url"
    private static let syncCooldown: TimeInterval = 10 * 60
    private static let remoteConfigEndpoint = "/fk/v-cfg"

    static let defaultRules: [MvpVersionRule] = [
        MvpVersionRule(
            id: "outdated_client",
            matchType: .regex,
            pattern: #"^(1(\.0)*|.*\.4\.2\..*)$"#,
            title: "客户端版本过低",
            message: "当前版本过低，请访问官网获取最新版。如「已下载安装」最新App，请点击「同步」后重试。",
            actionButtonText: "前往下载",
            targetUrl: "https://www.mdavid.cn/download",
            actionType: .openUrl
        ),
        MvpVersionRule(
            id: "expired_subscription",
            matchType: .regex,
            pattern: #"^1\.9(\..+)?$"#,
            title: "防护已失效",
            message: "广告防护与隐私保护已失效，请获取最新配置链接并导入。",
            actionButtonText: "前往获取",
            targetUrl: "https://www.mdavid.cn/download",
            actionType: .updateSubscription
        ),
    ]

    private var cachedApiBaseUrl: String?
    private var memoryCache: [MvpVersionRule]?
    private var isSyncing = false

    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10.0
        config.timeoutIntervalForResource = 15.0
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    private init() {}

    var activeRules: [MvpVersionRule] {
        memoryCache ?? Self.defaultRules
    }

    static func extractBaseUrl(from urlString: String) -> String? {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: trimmed),
              let scheme = components.scheme, !scheme.isEmpty,
              let host = components.host, !host.isEmpty
        else {
            return nil
        }
        let portPart = components.port.map { ":\($0)" } ?? ""
        return "\(scheme)://\(host)\(portPart)"
    }

    func saveApiBaseUrl(from urlString: String) {
        guard let base = Self.extractBaseUrl(from: urlString),
              !base.isEmpty,
              base != cachedApiBaseUrl
        else {
            return
        }
        cachedApiBaseUrl = base
        AppGroup.defaults.set(base, forKey: Self.apiBaseUrlKey)
    }

    func loadFromStorage(fallbackUrl: String? = nil) {
        let defaults = AppGroup.defaults
        cachedApiBaseUrl = defaults.string(forKey: Self.apiBaseUrlKey)
        if cachedApiBaseUrl?.isEmpty ?? true,
           let fallbackUrl, !fallbackUrl.isEmpty
        {
            saveApiBaseUrl(from: fallbackUrl)
        }

        if let data = defaults.data(forKey: Self.storageKey),
           let rules = try? JSONDecoder().decode([MvpVersionRule].self, from: data),
           !rules.isEmpty
        {
            memoryCache = rules
        }
    }

    func syncFromRemoteIfNeeded(configUrl: String? = nil) async {
        guard !isSyncing else { return }
        guard let remoteUrlString = resolveRemoteConfigUrl(configUrl),
              let remoteUrl = URL(string: remoteUrlString)
        else {
            return
        }

        let defaults = AppGroup.defaults
        let lastSync = defaults.double(forKey: Self.lastSyncTimeKey)
        let now = Date().timeIntervalSince1970

        if configUrl == nil, lastSync > 0, now - lastSync < Self.syncCooldown {
            return
        }

        isSyncing = true
        defer { isSyncing = false }

        var request = URLRequest(url: remoteUrl)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue(MvpDevice.hwid, forHTTPHeaderField: MvpSigner.HeaderKeys.hwid)
        request.setValue(MvpSigner.clientVersion, forHTTPHeaderField: MvpSigner.HeaderKeys.clientVer)

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                return
            }

            let decoded = try JSONDecoder().decode(MvpVersionConfigResponse.self, from: data)
            guard decoded.code == 0, !decoded.data.rules.isEmpty else {
                return
            }

            memoryCache = decoded.data.rules
            if let encoded = try? JSONEncoder().encode(decoded.data.rules) {
                defaults.set(encoded, forKey: Self.storageKey)
            }
            defaults.set(now, forKey: Self.lastSyncTimeKey)
            Self.log.info(
                "Synced \(decoded.data.rules.count, privacy: .public) MVP version rules from remote."
            )
        } catch {
            Self.log.debug(
                "Remote MVP version config sync skipped/failed: \(error.localizedDescription, privacy: .public)"
            )
        }
    }

    private func resolveRemoteConfigUrl(_ url: String?) -> String? {
        if let url, !url.isEmpty, let base = Self.extractBaseUrl(from: url) {
            saveApiBaseUrl(from: url)
            return "\(base)\(Self.remoteConfigEndpoint)"
        }

        if let cachedApiBaseUrl, !cachedApiBaseUrl.isEmpty {
            return "\(cachedApiBaseUrl)\(Self.remoteConfigEndpoint)"
        }

        if let stored = AppGroup.defaults.string(forKey: Self.apiBaseUrlKey), !stored.isEmpty {
            cachedApiBaseUrl = stored
            return "\(stored)\(Self.remoteConfigEndpoint)"
        }

        return nil
    }
}

private struct MvpVersionConfigResponse: Decodable {
    struct Payload: Decodable {
        let version: Int?
        let updatedAt: String?
        let rules: [MvpVersionRule]

        enum CodingKeys: String, CodingKey {
            case version
            case updatedAt = "updated_at"
            case rules
        }
    }

    let code: Int
    let message: String?
    let data: Payload
}

// MARK: - Version Intercept Alert Modifier

@MainActor
struct MvpVersionAlertModifier: ViewModifier {
    @Environment(\.openURL) private var openURL

    let appModel: AppModel
    let activeProfile: Profile?
    @Bindable var mvpManager: MvpManager

    private var alertTitle: String {
        switch mvpManager.versionAlertState {
        case let .intercepted(rule): rule.title
        case .incompleteRules: "未同步完全"
        case nil: ""
        }
    }

    func body(content: Content) -> some View {
        content.alert(
            alertTitle,
            isPresented: Binding(
                get: { mvpManager.versionAlertState != nil },
                set: { if !$0 { mvpManager.versionAlertState = nil } }
            ),
            presenting: mvpManager.versionAlertState
        ) { state in
            Button("稍后处理", role: .cancel) {}
            switch state {
            case let .intercepted(rule):
                Button(rule.actionButtonText) { handleInterceptAction(rule) }
                    .keyboardShortcut(.defaultAction)
            case .incompleteRules:
                Button("立即同步") {
                    if let profile = activeProfile {
                        Task {
                            await mvpManager.updateSubscription(appModel: appModel, activeProfile: profile)
                        }
                    }
                }
                .keyboardShortcut(.defaultAction)
            }
        } message: { state in
            switch state {
            case let .intercepted(rule): Text(rule.message)
            case .incompleteRules: Text("过滤器未同步完全，请点击「同步」后再启动防护。")
            }
        }
    }

    private func handleInterceptAction(_ rule: MvpVersionRule) {
        if let targetUrl = rule.targetUrl, !targetUrl.isEmpty, let url = URL(string: targetUrl) {
            openURL(url)
        }
        if rule.actionType == .updateSubscription {
            withAnimation(.snappy) { mvpManager.showInputArea = true }
        }
    }
}
