import Foundation

public struct AntigravityGroupQuota: Equatable, Sendable {
    public let groupName: String
    public let usedFiveHourPercent: Double?
    public let usedWeeklyPercent: Double?
    public let fiveHourResetIso: String?
    public let weeklyResetIso: String?

    public init(
        groupName: String,
        usedFiveHourPercent: Double?,
        usedWeeklyPercent: Double?,
        fiveHourResetIso: String?,
        weeklyResetIso: String?
    ) {
        self.groupName = groupName
        self.usedFiveHourPercent = usedFiveHourPercent
        self.usedWeeklyPercent = usedWeeklyPercent
        self.fiveHourResetIso = fiveHourResetIso
        self.weeklyResetIso = weeklyResetIso
    }

    /// Tightest quota percentage used across 5h and weekly windows (0..100).
    public var primaryUsedPercent: Double {
        let candidates = [usedFiveHourPercent, usedWeeklyPercent].compactMap { $0 }
        guard let highest = candidates.max() else { return 0 }
        return min(100, max(0, (highest * 10).rounded() / 10))
    }

    public var summaryLabel: String {
        let h5 = usedFiveHourPercent.map { "5ч: \(Int($0.rounded()))%" }
        let wk = usedWeeklyPercent.map { "Нед: \(Int($0.rounded()))%" }
        let parts = [h5, wk].compactMap { $0 }
        return parts.isEmpty ? "Квота Antigravity" : parts.joined(separator: " · ")
    }

    public var primaryResetDateShort: String {
        let chosenIso: String?
        if let h5 = usedFiveHourPercent, let wk = usedWeeklyPercent, h5 >= wk {
            chosenIso = fiveHourResetIso ?? weeklyResetIso
        } else {
            chosenIso = weeklyResetIso ?? fiveHourResetIso
        }
        guard let iso = chosenIso, iso.count >= 10 else {
            return "автосброс"
        }
        return String(iso.prefix(10))
    }
}

public struct AntigravityQuotaReport: Equatable, Sendable {
    public let gemini: AntigravityGroupQuota?
    public let thirdParty: AntigravityGroupQuota?
    public let rawTextFallback: String?

    public init(
        gemini: AntigravityGroupQuota?,
        thirdParty: AntigravityGroupQuota?,
        rawTextFallback: String? = nil
    ) {
        self.gemini = gemini
        self.thirdParty = thirdParty
        self.rawTextFallback = rawTextFallback
    }
}

public enum AntigravityUsageError: LocalizedError {
    case binaryNotFound
    case executionFailed(String)
    case invalidPayload

    public var errorDescription: String? {
        switch self {
        case .binaryNotFound:
            return "Команда agy не найдена в системе (~/.local/bin/agy)."
        case .executionFailed(let detail):
            return "Ошибка agy usage: \(detail)"
        case .invalidPayload:
            return "Не удалось разобрать ответ agy usage --json."
        }
    }
}

public enum AntigravityUsageParser {
    private struct CLIResponse: Decodable {
        struct CommandPayload: Decodable {
            struct UsageData: Decodable {
                struct QuotaGroup: Decodable {
                    struct Bucket: Decodable {
                        let id: String?
                        let name: String?
                        let window: String?
                        let remaining_fraction: Double?
                        let reset_time: String?
                    }

                    let name: String
                    let buckets: [Bucket]?
                }

                let groups: [QuotaGroup]?
            }

            let name: String?
            let data: UsageData?
        }

        let status: String?
        let response: String?
        let command: CommandPayload?
    }

    public static func parse(data: Data) throws -> AntigravityQuotaReport {
        let decoder = JSONDecoder()
        guard let decoded = try? decoder.decode(CLIResponse.self, from: data),
              let groups = decoded.command?.data?.groups else {
            throw AntigravityUsageError.invalidPayload
        }

        var geminiQuota: AntigravityGroupQuota?
        var thirdPartyQuota: AntigravityGroupQuota?

        for group in groups {
            var fiveHourUsed: Double?
            var weeklyUsed: Double?
            var fiveHourReset: String?
            var weeklyReset: String?

            for bucket in group.buckets ?? [] {
                guard let remaining = bucket.remaining_fraction else { continue }
                let rawUsed = (1.0 - remaining) * 100.0
                let usedPct = min(100.0, max(0.0, (rawUsed * 10.0).rounded() / 10.0))
                let windowKind = (bucket.window ?? "").lowercased()
                if windowKind == "5h" {
                    fiveHourUsed = usedPct
                    fiveHourReset = bucket.reset_time
                } else if windowKind == "weekly" {
                    weeklyUsed = usedPct
                    weeklyReset = bucket.reset_time
                }
            }

            let item = AntigravityGroupQuota(
                groupName: group.name,
                usedFiveHourPercent: fiveHourUsed,
                usedWeeklyPercent: weeklyUsed,
                fiveHourResetIso: fiveHourReset,
                weeklyResetIso: weeklyReset
            )

            let lower = group.name.lowercased()
            if lower.contains("gemini") {
                geminiQuota = item
            } else if lower.contains("claude") || lower.contains("gpt") || lower.contains("3p") {
                thirdPartyQuota = item
            }
        }

        return AntigravityQuotaReport(
            gemini: geminiQuota,
            thirdParty: thirdPartyQuota,
            rawTextFallback: decoded.response
        )
    }
}

public enum AntigravityUsageFetcher {
    public static func findBinaryPath() -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = [
            "\(home)/.local/bin/agy",
            "/opt/homebrew/bin/agy",
            "/usr/local/bin/agy",
            "/Applications/Antigravity.app/Contents/Resources/app/bin/agy"
        ]
        for path in candidates where FileManager.default.isExecutableFile(atPath: path) {
            return path
        }
        return nil
    }

    public static func fetchQuota() async throws -> AntigravityQuotaReport {
        try await Task.detached(priority: .utility) {
            guard let binaryPath = findBinaryPath() else {
                throw AntigravityUsageError.binaryNotFound
            }

            let process = Process()
            process.executableURL = URL(fileURLWithPath: binaryPath)
            process.arguments = ["usage", "--json"]

            let stdoutPipe = Pipe()
            let stderrPipe = Pipe()
            process.standardOutput = stdoutPipe
            process.standardError = stderrPipe

            try process.run()
            process.waitUntilExit()

            let outData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
            if process.terminationStatus != 0 {
                let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                let errText = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
                    ?? "exit code \(process.terminationStatus)"
                throw AntigravityUsageError.executionFailed(errText)
            }

            return try AntigravityUsageParser.parse(data: outData)
        }.value
    }
}
