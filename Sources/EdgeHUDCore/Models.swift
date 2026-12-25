import Foundation

public enum CurrencyCode: String, Codable, CaseIterable, Sendable {
    case usd = "USD"
    case eur = "EUR"
    case rub = "RUB"

    public var symbol: String {
        switch self {
        case .usd: return "$"
        case .eur: return "€"
        case .rub: return "₽"
        }
    }

    public var rateFromUsd: Double {
        switch self {
        case .usd: return 1.0
        case .eur: return 0.92
        case .rub: return 98.0
        }
    }

    public func format(usdAmount: Double) -> String {
        let converted = max(0, usdAmount) * rateFromUsd
        switch self {
        case .rub:
            return "\(Int(converted.rounded())) \(symbol)"
        case .usd, .eur:
            return "\(symbol)\(String(format: "%.2f", converted))"
        }
    }
}

public enum ProviderKind: String, Codable, CaseIterable, Sendable {
    case antigravity
    case anthropic
    case openai
    case cursor
    case gemini
    case perplexity
    case copilot
    case xai
    case openrouter
    case deepseek
    case custom

    public var defaultHexColor: String {
        switch self {
        case .antigravity: return "#4F8EFF"
        case .anthropic: return "#FB7185"
        case .openai: return "#A78BFA"
        case .cursor: return "#38BDF8"
        case .gemini: return "#60A5FA"
        case .perplexity: return "#34D399"
        case .copilot: return "#818CF8"
        case .xai: return "#E2E8F0"
        case .openrouter: return "#FBBF24"
        case .deepseek: return "#22D3EE"
        case .custom: return "#CBD5E1"
        }
    }

    public var displayName: String {
        switch self {
        case .antigravity: return "Google Antigravity"
        case .anthropic: return "Claude / Anthropic"
        case .openai: return "ChatGPT / OpenAI"
        case .cursor: return "Cursor"
        case .gemini: return "Google Gemini"
        case .perplexity: return "Perplexity"
        case .copilot: return "GitHub Copilot"
        case .xai: return "Grok / xAI"
        case .openrouter: return "OpenRouter"
        case .deepseek: return "DeepSeek"
        case .custom: return "Свой сервис"
        }
    }

    public var supportsLiveApi: Bool {
        switch self {
        case .openrouter, .deepseek, .openai, .anthropic:
            return true
        default:
            return false
        }
    }

    public var supportsLiveSync: Bool {
        supportsLiveApi || self == .antigravity
    }

    public var apiKeyHint: String {
        switch self {
        case .openrouter:
            return "sk-or-v1-... (обычный или provisioning ключ)"
        case .deepseek:
            return "sk-... (API ключ DeepSeek)"
        case .openai:
            return "sk-admin-... (Admin Key с правом organization/costs)"
        case .anthropic:
            return "sk-ant-admin... (Admin Key для cost_report)"
        default:
            return "API ключ"
        }
    }
}

public enum PlanKind: String, Codable, CaseIterable, Sendable {
    case subscription
    case apiBudget = "api_budget"

    public var label: String {
        switch self {
        case .subscription: return "Подписка"
        case .apiBudget: return "API баланс"
        }
    }
}

public struct SubscriptionPlan: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var provider: ProviderKind
    public var kind: PlanKind
    public var priceMonthlyUsd: Double
    public var usedAmount: Double
    public var limitAmount: Double
    public var quotaWindowLabel: String
    public var nextBillingDate: String
    public var colorHex: String
    public var isPaused: Bool
    public var isPinned: Bool
    public var showInDock: Bool
    public var liveApiEnabled: Bool
    public var secretRef: String?
    public var lastSyncedIso: String?
    public var lastSyncError: String?

    public init(
        id: String,
        name: String,
        provider: ProviderKind,
        kind: PlanKind,
        priceMonthlyUsd: Double,
        usedAmount: Double,
        limitAmount: Double,
        quotaWindowLabel: String,
        nextBillingDate: String,
        colorHex: String? = nil,
        isPaused: Bool = false,
        isPinned: Bool = false,
        showInDock: Bool = true,
        liveApiEnabled: Bool = false,
        secretRef: String? = nil,
        lastSyncedIso: String? = nil,
        lastSyncError: String? = nil
    ) {
        self.id = id
        self.name = name
        self.provider = provider
        self.kind = kind
        self.priceMonthlyUsd = max(0, priceMonthlyUsd)
        self.usedAmount = max(0, usedAmount)
        self.limitAmount = max(0, limitAmount)
        self.quotaWindowLabel = quotaWindowLabel
        self.nextBillingDate = nextBillingDate
        self.colorHex = colorHex ?? provider.defaultHexColor
        self.isPaused = isPaused
        self.isPinned = isPinned
        self.showInDock = showInDock
        self.liveApiEnabled = liveApiEnabled
        self.secretRef = secretRef
        self.lastSyncedIso = lastSyncedIso
        self.lastSyncError = lastSyncError
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        provider = try c.decode(ProviderKind.self, forKey: .provider)
        kind = try c.decode(PlanKind.self, forKey: .kind)
        priceMonthlyUsd = try c.decode(Double.self, forKey: .priceMonthlyUsd)
        usedAmount = try c.decode(Double.self, forKey: .usedAmount)
        limitAmount = try c.decode(Double.self, forKey: .limitAmount)
        quotaWindowLabel = try c.decodeIfPresent(String.self, forKey: .quotaWindowLabel) ?? "Лимит"
        nextBillingDate = try c.decodeIfPresent(String.self, forKey: .nextBillingDate) ?? "2027-01-15"
        colorHex = try c.decodeIfPresent(String.self, forKey: .colorHex) ?? provider.defaultHexColor
        isPaused = try c.decodeIfPresent(Bool.self, forKey: .isPaused) ?? false
        isPinned = try c.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        showInDock = try c.decodeIfPresent(Bool.self, forKey: .showInDock) ?? true
        liveApiEnabled = try c.decodeIfPresent(Bool.self, forKey: .liveApiEnabled) ?? false
        secretRef = try c.decodeIfPresent(String.self, forKey: .secretRef)
        lastSyncedIso = try c.decodeIfPresent(String.self, forKey: .lastSyncedIso)
        lastSyncError = try c.decodeIfPresent(String.self, forKey: .lastSyncError)
    }

    public var rawPercent: Double {
        guard limitAmount > 0 else { return 0 }
        return (max(0, usedAmount) / limitAmount) * 100.0
    }

    public var clampedPercent: Int {
        min(100, max(0, Int(rawPercent.rounded())))
    }

    public var spentUsd: Double {
        if kind == .apiBudget {
            return max(0, usedAmount)
        }
        return (max(0, priceMonthlyUsd) * min(100.0, max(0, rawPercent))) / 100.0
    }

    public var remainingUsd: Double {
        let budget = kind == .apiBudget ? max(0, limitAmount) : max(0, priceMonthlyUsd)
        return max(0, budget - spentUsd)
    }

    public var budgetUsd: Double {
        kind == .apiBudget ? max(0, limitAmount) : max(0, priceMonthlyUsd)
    }
}

public struct CatalogPreset: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let provider: ProviderKind
    public let kind: PlanKind
    public let defaultPriceUsd: Double
    public let defaultLimit: Double
    public let quotaWindowLabel: String

    public func makePlan(nextBillingDate: String = "2027-01-15") -> SubscriptionPlan {
        SubscriptionPlan(
            id: id,
            name: title,
            provider: provider,
            kind: kind,
            priceMonthlyUsd: defaultPriceUsd,
            usedAmount: 0,
            limitAmount: defaultLimit,
            quotaWindowLabel: quotaWindowLabel,
            nextBillingDate: nextBillingDate
        )
    }

    public static let all: [CatalogPreset] = [
        CatalogPreset(id: "antigravity-gemini", title: "Antigravity · Gemini", subtitle: "Живая квота agy CLI (Neon/Carbon)", provider: .antigravity, kind: .subscription, defaultPriceUsd: 20, defaultLimit: 100, quotaWindowLabel: "Квота Gemini (agy CLI)"),
        CatalogPreset(id: "antigravity-3p", title: "Antigravity · Claude/GPT", subtitle: "Живая квота 3P agy CLI (Claude/GPT)", provider: .antigravity, kind: .subscription, defaultPriceUsd: 20, defaultLimit: 100, quotaWindowLabel: "Квота 3P моделей (agy CLI)"),
        CatalogPreset(id: "claude-pro", title: "Claude Pro", subtitle: "$20/мес · чат и Claude Code", provider: .anthropic, kind: .subscription, defaultPriceUsd: 20, defaultLimit: 100, quotaWindowLabel: "5ч окно квоты"),
        CatalogPreset(id: "claude-max", title: "Claude Max", subtitle: "$100/мес · расширенный лимит", provider: .anthropic, kind: .subscription, defaultPriceUsd: 100, defaultLimit: 100, quotaWindowLabel: "5ч окно квоты"),
        CatalogPreset(id: "chatgpt-plus", title: "ChatGPT Plus", subtitle: "$20/мес · GPT и Codex", provider: .openai, kind: .subscription, defaultPriceUsd: 20, defaultLimit: 100, quotaWindowLabel: "Недельная квота"),
        CatalogPreset(id: "chatgpt-pro", title: "ChatGPT Pro", subtitle: "$200/мес · безлимитный доступ", provider: .openai, kind: .subscription, defaultPriceUsd: 200, defaultLimit: 100, quotaWindowLabel: "Месячный доступ"),
        CatalogPreset(id: "cursor-pro", title: "Cursor Pro", subtitle: "$20/мес · IDE-агент", provider: .cursor, kind: .subscription, defaultPriceUsd: 20, defaultLimit: 500, quotaWindowLabel: "Fast requests"),
        CatalogPreset(id: "gemini-pro", title: "Gemini AI Pro", subtitle: "$20/мес · Gemini и CLI", provider: .gemini, kind: .subscription, defaultPriceUsd: 20, defaultLimit: 100, quotaWindowLabel: "Дневной лимит"),
        CatalogPreset(id: "perplexity-pro", title: "Perplexity Pro", subtitle: "$20/мес · AI-поиск", provider: .perplexity, kind: .subscription, defaultPriceUsd: 20, defaultLimit: 100, quotaWindowLabel: "Месячный лимит"),
        CatalogPreset(id: "github-copilot", title: "GitHub Copilot", subtitle: "$10/мес · автодополнение и чат", provider: .copilot, kind: .subscription, defaultPriceUsd: 10, defaultLimit: 100, quotaWindowLabel: "Premium requests"),
        CatalogPreset(id: "supergrok", title: "SuperGrok", subtitle: "$30/мес · xAI Grok", provider: .xai, kind: .subscription, defaultPriceUsd: 30, defaultLimit: 100, quotaWindowLabel: "Месячный лимит"),
        CatalogPreset(id: "openrouter-api", title: "OpenRouter API", subtitle: "По живому API баланса", provider: .openrouter, kind: .apiBudget, defaultPriceUsd: 35, defaultLimit: 35, quotaWindowLabel: "Кредиты OpenRouter"),
        CatalogPreset(id: "deepseek-api", title: "DeepSeek API", subtitle: "По живому API баланса", provider: .deepseek, kind: .apiBudget, defaultPriceUsd: 20, defaultLimit: 20, quotaWindowLabel: "Баланс DeepSeek"),
    ]
}

public struct TotalsSummary: Equatable, Sendable {
    public let activeCount: Int
    public let pausedCount: Int
    public let monthlyBudgetUsd: Double
    public let spentUsd: Double
    public let remainingUsd: Double
    public let averagePercent: Int

    public static func calculate(from plans: [SubscriptionPlan]) -> TotalsSummary {
        var active = 0
        var paused = 0
        var budget = 0.0
        var spent = 0.0
        var remaining = 0.0
        var pctSum = 0

        for plan in plans {
            if plan.isPaused {
                paused += 1
                continue
            }
            active += 1
            budget += plan.budgetUsd
            spent += plan.spentUsd
            remaining += plan.remainingUsd
            pctSum += plan.clampedPercent
        }

        return TotalsSummary(
            activeCount: active,
            pausedCount: paused,
            monthlyBudgetUsd: (budget * 100).rounded() / 100,
            spentUsd: (spent * 100).rounded() / 100,
            remainingUsd: (remaining * 100).rounded() / 100,
            averagePercent: active > 0 ? Int((Double(pctSum) / Double(active)).rounded()) : 0
        )
    }
}

public struct HUDConfigPayload: Codable, Equatable, Sendable {
    public var currency: CurrencyCode
    public var isDemo: Bool
    public var plans: [SubscriptionPlan]

    public init(currency: CurrencyCode, isDemo: Bool, plans: [SubscriptionPlan]) {
        self.currency = currency
        self.isDemo = isDemo
        self.plans = plans
    }

    public static let demo = HUDConfigPayload(
        currency: .usd,
        isDemo: true,
        plans: [
            SubscriptionPlan(
                id: "claude-max",
                name: "Claude Max",
                provider: .anthropic,
                kind: .subscription,
                priceMonthlyUsd: 100,
                usedAmount: 73,
                limitAmount: 100,
                quotaWindowLabel: "5ч окно квоты",
                nextBillingDate: "2027-01-04"
            ),
            SubscriptionPlan(
                id: "chatgpt-plus",
                name: "ChatGPT Plus",
                provider: .openai,
                kind: .subscription,
                priceMonthlyUsd: 20,
                usedAmount: 21,
                limitAmount: 100,
                quotaWindowLabel: "Недельная квота",
                nextBillingDate: "2027-01-12"
            ),
            SubscriptionPlan(
                id: "cursor-pro",
                name: "Cursor Pro",
                provider: .cursor,
                kind: .subscription,
                priceMonthlyUsd: 20,
                usedAmount: 360,
                limitAmount: 500,
                quotaWindowLabel: "Fast requests",
                nextBillingDate: "2026-12-28"
            ),
            SubscriptionPlan(
                id: "gemini-pro",
                name: "Gemini AI Pro",
                provider: .gemini,
                kind: .subscription,
                priceMonthlyUsd: 20,
                usedAmount: 38,
                limitAmount: 100,
                quotaWindowLabel: "Дневной лимит",
                nextBillingDate: "2027-01-08"
            ),
            SubscriptionPlan(
                id: "perplexity-pro",
                name: "Perplexity Pro",
                provider: .perplexity,
                kind: .subscription,
                priceMonthlyUsd: 20,
                usedAmount: 12,
                limitAmount: 100,
                quotaWindowLabel: "Месячный лимит",
                nextBillingDate: "2027-01-02"
            ),
        ]
    )
}

public final class HUDConfigStore: @unchecked Sendable {
    public let configURL: URL

    public init(configURL: URL? = nil) {
        if let configURL {
            self.configURL = configURL
        } else {
            let home = FileManager.default.homeDirectoryForCurrentUser
            self.configURL = home.appendingPathComponent(".edge-ai-sub-hud.json")
        }
    }

    public func load() -> HUDConfigPayload {
        guard FileManager.default.fileExists(atPath: configURL.path),
              let data = try? Data(contentsOf: configURL),
              let decoded = try? JSONDecoder().decode(HUDConfigPayload.self, from: data)
        else {
            return .demo
        }
        return decoded
    }

    public func save(_ payload: HUDConfigPayload) throws {
        let dir = configURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(payload)
        try data.write(to: configURL, options: .atomic)
    }

    public func modificationDate() -> Date? {
        let attrs = try? FileManager.default.attributesOfItem(atPath: configURL.path)
        return attrs?[.modificationDate] as? Date
    }
}

/// Stores API keys locally in a user-only (chmod 600) secrets file or resolves `env:VAR_NAME`.
public final class SecretsStore: @unchecked Sendable {
    public let secretsURL: URL

    public init(secretsURL: URL? = nil) {
        if let secretsURL {
            self.secretsURL = secretsURL
        } else {
            let home = FileManager.default.homeDirectoryForCurrentUser
            self.secretsURL = home.appendingPathComponent(".edge-ai-sub-hud.secrets.json")
        }
    }

    public func loadAll() -> [String: String] {
        guard FileManager.default.fileExists(atPath: secretsURL.path),
              let data = try? Data(contentsOf: secretsURL),
              let dict = try? JSONDecoder().decode([String: String].self, from: data)
        else {
            return [:]
        }
        return dict
    }

    public func resolveSecret(ref: String?) -> String? {
        guard let ref, !ref.isEmpty else { return nil }
        if ref.hasPrefix("env:") {
            let varName = String(ref.dropFirst(4))
            return ProcessInfo.processInfo.environment[varName]
        }
        return loadAll()[ref]
    }

    public func saveSecret(id: String, value: String) throws {
        var all = loadAll()
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            all.removeValue(forKey: id)
        } else {
            all[id] = trimmed
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(all)
        try data.write(to: secretsURL, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: secretsURL.path)
    }
}

public enum AgentSetupGenerator {
    public static func buildPrompt(configPath: String, secretsPath: String) -> String {
        """
        Настрой мой трекер AI-подписок EdgeAISubHUD на этом Mac.

        1. Проверь без чтения лишних секретов, какими AI-инструментами и CLI я пользуюсь:
           - Наличие `~/.claude` (Claude Code), `~/.codex` (Codex CLI), `~/.gemini`, настроек Cursor / Copilot;
           - Какие переменные окружения API заданы в shell (`OPENROUTER_API_KEY`, `DEEPSEEK_API_KEY`, `OPENAI_ADMIN_KEY`, `ANTHROPIC_ADMIN_KEY`) — не печатай значения ключей в чат!
        2. Спроси у меня одним коротким списком, какие платные подписки у меня активны сейчас (например: Claude Max/Pro, ChatGPT Plus/Pro, Cursor Pro, Gemini AI Pro, Perplexity Pro, GitHub Copilot, SuperGrok) и какие у них даты списания.
        3. Запиши итоговый JSON в `\(configPath)` по схеме:
           {
             "currency": "USD",
             "isDemo": false,
             "plans": [
               {
                 "id": "claude-max",
                 "name": "Claude Max",
                 "provider": "anthropic",
                 "kind": "subscription",
                 "priceMonthlyUsd": 100,
                 "usedAmount": 45,
                 "limitAmount": 100,
                 "quotaWindowLabel": "5ч окно квоты",
                 "nextBillingDate": "2027-01-04",
                 "isPaused": false,
                 "isPinned": false,
                 "liveApiEnabled": false
               },
               {
                 "id": "openrouter-api",
                 "name": "OpenRouter API",
                 "provider": "openrouter",
                 "kind": "api_budget",
                 "priceMonthlyUsd": 35,
                 "usedAmount": 0,
                 "limitAmount": 35,
                 "quotaWindowLabel": "Кредиты OpenRouter",
                 "nextBillingDate": "2027-01-01",
                 "liveApiEnabled": true,
                 "secretRef": "env:OPENROUTER_API_KEY"
               }
             ]
           }
        4. Если ключ не в env-переменной, а пользователь передал его для подключения, сохрани только в `\(secretsPath)` (права 0600) и укажи `"secretRef": "<plan-id>"`.
        5. Доступные значения `provider`: `anthropic`, `openai`, `cursor`, `gemini`, `perplexity`, `copilot`, `xai`, `openrouter`, `deepseek`, `custom`. Виджет EdgeAISubHUD подхватит файл автоматически.
        """
    }
}
