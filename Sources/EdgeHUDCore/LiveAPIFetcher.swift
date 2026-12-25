import Foundation

public struct LiveUsageSnapshot: Equatable, Sendable {
    public let usedUsd: Double
    public let limitUsd: Double
    public let providerLabel: String

    public init(usedUsd: Double, limitUsd: Double, providerLabel: String) {
        self.usedUsd = max(0, usedUsd)
        self.limitUsd = max(0, limitUsd)
        self.providerLabel = providerLabel
    }
}

public enum LiveAPIError: Error, LocalizedError, Sendable {
    case unsupportedProvider(ProviderKind)
    case missingApiKey
    case httpError(Int, String)
    case invalidResponse(String)

    public var errorDescription: String? {
        switch self {
        case .unsupportedProvider(let p):
            return "Провайдер \(p.displayName) не отдаёт публичный API биллинга."
        case .missingApiKey:
            return "Не найден API ключ (проверьте ввод или env-переменную)."
        case .httpError(let code, let body):
            return "Ошибка API (HTTP \(code)): \(body.prefix(120))"
        case .invalidResponse(let msg):
            return "Некорректный ответ API: \(msg)"
        }
    }
}

public enum LiveAPIFetcher {
    public static func fetchUsage(for plan: SubscriptionPlan, apiKey: String) async throws -> LiveUsageSnapshot {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else { throw LiveAPIError.missingApiKey }

        switch plan.provider {
        case .openrouter:
            return try await fetchOpenRouter(apiKey: trimmedKey)
        case .deepseek:
            return try await fetchDeepSeek(apiKey: trimmedKey, fallbackBudgetUsd: max(plan.limitAmount, plan.priceMonthlyUsd))
        case .openai:
            return try await fetchOpenAICosts(apiKey: trimmedKey, budgetUsd: max(plan.limitAmount, plan.priceMonthlyUsd))
        case .anthropic:
            return try await fetchAnthropicCosts(apiKey: trimmedKey, budgetUsd: max(plan.limitAmount, plan.priceMonthlyUsd))
        default:
            throw LiveAPIError.unsupportedProvider(plan.provider)
        }
    }

    // MARK: - Network calls

    private static func fetchOpenRouter(apiKey: String) async throws -> LiveUsageSnapshot {
        // Try /api/v1/credits first (account-wide balance), fallback to /api/v1/key (key-scoped limit)
        let creditsURL = URL(string: "https://openrouter.ai/api/v1/credits")!
        var req = URLRequest(url: creditsURL)
        req.timeoutInterval = 12
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode),
           let parsed = try? parseOpenRouterCredits(data) {
            return parsed
        }

        let keyURL = URL(string: "https://openrouter.ai/api/v1/key")!
        var keyReq = URLRequest(url: keyURL)
        keyReq.timeoutInterval = 12
        keyReq.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let (keyData, keyResp) = try await URLSession.shared.data(for: keyReq)
        try validateHTTP(keyResp, data: keyData)
        return try parseOpenRouterKey(keyData)
    }

    private static func fetchDeepSeek(apiKey: String, fallbackBudgetUsd: Double) async throws -> LiveUsageSnapshot {
        let url = URL(string: "https://api.deepseek.com/user/balance")!
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, resp) = try await URLSession.shared.data(for: req)
        try validateHTTP(resp, data: data)
        return try parseDeepSeekBalance(data, fallbackBudgetUsd: fallbackBudgetUsd)
    }

    private static func fetchOpenAICosts(apiKey: String, budgetUsd: Double) async throws -> LiveUsageSnapshot {
        let startOfMonth = startOfCurrentMonthUnix()
        let url = URL(string: "https://api.openai.com/v1/organization/costs?start_time=\(startOfMonth)&limit=31")!
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let (data, resp) = try await URLSession.shared.data(for: req)
        try validateHTTP(resp, data: data)
        return try parseOpenAICosts(data, budgetUsd: budgetUsd)
    }

    private static func fetchAnthropicCosts(apiKey: String, budgetUsd: Double) async throws -> LiveUsageSnapshot {
        let isoStart = startOfCurrentMonthISO8601()
        let encoded = isoStart.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? isoStart
        let url = URL(string: "https://api.anthropic.com/v1/organizations/cost_report?starting_at=\(encoded)&bucket_width=1d")!
        var req = URLRequest(url: url)
        req.timeoutInterval = 12
        req.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

        let (data, resp) = try await URLSession.shared.data(for: req)
        try validateHTTP(resp, data: data)
        return try parseAnthropicCosts(data, budgetUsd: budgetUsd)
    }

    private static func validateHTTP(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else {
            throw LiveAPIError.invalidResponse("Не HTTP ответ")
        }
        guard (200..<300).contains(http.statusCode) else {
            let text = String(data: data, encoding: .utf8) ?? ""
            throw LiveAPIError.httpError(http.statusCode, text)
        }
    }

    // MARK: - Pure JSON Parsers (unit-tested)

    public static func parseOpenRouterCredits(_ data: Data) throws -> LiveUsageSnapshot {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let payload = root["data"] as? [String: Any]
        else {
            throw LiveAPIError.invalidResponse("Ожидался объект data")
        }
        let totalCredits = (payload["total_credits"] as? NSNumber)?.doubleValue ?? 0
        let totalUsage = (payload["total_usage"] as? NSNumber)?.doubleValue ?? 0
        return LiveUsageSnapshot(
            usedUsd: round2(totalUsage),
            limitUsd: round2(max(totalCredits, totalUsage)),
            providerLabel: "OpenRouter Credits"
        )
    }

    public static func parseOpenRouterKey(_ data: Data) throws -> LiveUsageSnapshot {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let payload = root["data"] as? [String: Any]
        else {
            throw LiveAPIError.invalidResponse("Ожидался объект data")
        }
        let usage = (payload["usage"] as? NSNumber)?.doubleValue ?? 0
        let limit = (payload["limit"] as? NSNumber)?.doubleValue ?? max(usage, 10)
        return LiveUsageSnapshot(
            usedUsd: round2(usage),
            limitUsd: round2(limit),
            providerLabel: "OpenRouter Key"
        )
    }

    public static func parseDeepSeekBalance(_ data: Data, fallbackBudgetUsd: Double) throws -> LiveUsageSnapshot {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let infos = root["balance_infos"] as? [[String: Any]]
        else {
            throw LiveAPIError.invalidResponse("Ожидался массив balance_infos")
        }
        let usdInfo = infos.first(where: { ($0["currency"] as? String) == "USD" }) ?? infos.first
        let rawBalance = usdInfo?["total_balance"]
        let balanceUsd: Double
        if let str = rawBalance as? String, let val = Double(str) {
            balanceUsd = val
        } else if let num = rawBalance as? NSNumber {
            balanceUsd = num.doubleValue
        } else {
            balanceUsd = 0
        }
        let effectiveBudget = max(fallbackBudgetUsd, balanceUsd)
        let spent = max(0, effectiveBudget - balanceUsd)
        return LiveUsageSnapshot(
            usedUsd: round2(spent),
            limitUsd: round2(effectiveBudget),
            providerLabel: "DeepSeek Balance"
        )
    }

    public static func parseOpenAICosts(_ data: Data, budgetUsd: Double) throws -> LiveUsageSnapshot {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let buckets = root["data"] as? [[String: Any]]
        else {
            throw LiveAPIError.invalidResponse("Ожидался массив data")
        }
        var totalUsd = 0.0
        for bucket in buckets {
            if let results = bucket["results"] as? [[String: Any]] {
                for item in results {
                    if let amount = item["amount"] as? [String: Any] {
                        if let num = amount["value"] as? NSNumber {
                            totalUsd += num.doubleValue
                        } else if let str = amount["value"] as? String, let val = Double(str) {
                            totalUsd += val
                        }
                    }
                }
            }
        }
        return LiveUsageSnapshot(
            usedUsd: round2(totalUsd),
            limitUsd: round2(max(budgetUsd, totalUsd)),
            providerLabel: "OpenAI Org Costs"
        )
    }

    public static func parseAnthropicCosts(_ data: Data, budgetUsd: Double) throws -> LiveUsageSnapshot {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let buckets = root["data"] as? [[String: Any]]
        else {
            throw LiveAPIError.invalidResponse("Ожидался массив data")
        }
        var totalUsd = 0.0
        for bucket in buckets {
            if let results = bucket["results"] as? [[String: Any]] {
                for item in results {
                    if let amountStr = item["amount"] as? String, let cents = Double(amountStr) {
                        totalUsd += cents / 100.0
                    } else if let num = item["amount"] as? NSNumber {
                        totalUsd += num.doubleValue / 100.0
                    }
                }
            }
        }
        return LiveUsageSnapshot(
            usedUsd: round2(totalUsd),
            limitUsd: round2(max(budgetUsd, totalUsd)),
            providerLabel: "Anthropic Org Costs"
        )
    }

    private static func startOfCurrentMonthUnix() -> Int {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let comps = cal.dateComponents([.year, .month], from: Date())
        let start = cal.date(from: comps) ?? Date()
        return Int(start.timeIntervalSince1970)
    }

    private static func startOfCurrentMonthISO8601() -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let comps = cal.dateComponents([.year, .month], from: Date())
        let start = cal.date(from: comps) ?? Date()
        return ISO8601DateFormatter().string(from: start)
    }

    private static func round2(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }
}
