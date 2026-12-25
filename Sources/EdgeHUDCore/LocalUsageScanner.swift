import Foundation

public struct LocalCLITelemetry: Equatable, Sendable {
    public let claudeSessionsFound: Int
    public let claudeInputTokens: Int
    public let claudeOutputTokens: Int
    public let claudeCacheReadTokens: Int
    public let codexSessionsFound: Int
    public let codexTotalTokens: Int
    public let scannedAt: Date

    public var totalTokens: Int {
        claudeInputTokens + claudeOutputTokens + claudeCacheReadTokens + codexTotalTokens
    }

    public var estimatedClaudeApiValueUsd: Double {
        // Approximate blended Sonnet-class reference rates ($3/1M in, $15/1M out, $0.30/1M cache read)
        let inCost = (Double(claudeInputTokens) / 1_000_000.0) * 3.0
        let outCost = (Double(claudeOutputTokens) / 1_000_000.0) * 15.0
        let cacheCost = (Double(claudeCacheReadTokens) / 1_000_000.0) * 0.30
        return ((inCost + outCost + cacheCost) * 100).rounded() / 100
    }
}

public enum LocalUsageScanner {
    public static func scanDefaultLocations(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        maxFilesPerTool: Int = 25
    ) -> LocalCLITelemetry {
        let claudeDir = homeDirectory.appendingPathComponent(".claude/projects")
        let codexDir = homeDirectory.appendingPathComponent(".codex/sessions")

        let claudeFiles = recentJsonlFiles(in: claudeDir, limit: maxFilesPerTool)
        let codexFiles = recentJsonlFiles(in: codexDir, limit: maxFilesPerTool)

        var claudeIn = 0
        var claudeOut = 0
        var claudeCache = 0

        for file in claudeFiles {
            if let text = try? String(contentsOf: file, encoding: .utf8) {
                let parsed = parseClaudeJsonl(text)
                claudeIn += parsed.inputTokens
                claudeOut += parsed.outputTokens
                claudeCache += parsed.cacheReadTokens
            }
        }

        var codexTotal = 0
        for file in codexFiles {
            if let text = try? String(contentsOf: file, encoding: .utf8) {
                codexTotal += parseCodexJsonl(text)
            }
        }

        return LocalCLITelemetry(
            claudeSessionsFound: claudeFiles.count,
            claudeInputTokens: claudeIn,
            claudeOutputTokens: claudeOut,
            claudeCacheReadTokens: claudeCache,
            codexSessionsFound: codexFiles.count,
            codexTotalTokens: codexTotal,
            scannedAt: Date()
        )
    }

    public static func parseClaudeJsonl(_ content: String) -> (inputTokens: Int, outputTokens: Int, cacheReadTokens: Int) {
        var inputTokens = 0
        var outputTokens = 0
        var cacheReadTokens = 0

        for rawLine in content.split(whereSeparator: \.isNewline) {
            guard let data = String(rawLine).data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            else { continue }

            // Supports both Claude Code nested `message.usage` and flat JSONL usage lines
            let usageDict: [String: Any]? =
                (obj["message"] as? [String: Any])?["usage"] as? [String: Any]
                ?? (obj["usage"] as? [String: Any])
                ?? (obj["input_tokens"] != nil || obj["output_tokens"] != nil ? obj : nil)

            if let usage = usageDict {
                inputTokens += max(0, (usage["input_tokens"] as? NSNumber)?.intValue ?? 0)
                outputTokens += max(0, (usage["output_tokens"] as? NSNumber)?.intValue ?? 0)
                cacheReadTokens += max(0, (usage["cache_read_input_tokens"] as? NSNumber)?.intValue ?? 0)
            }
        }

        return (inputTokens, outputTokens, cacheReadTokens)
    }

    public static func parseCodexJsonl(_ content: String) -> Int {
        var maxSessionTotal = 0
        var sumIncremental = 0

        for rawLine in content.split(whereSeparator: \.isNewline) {
            guard let data = String(rawLine).data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            else { continue }

            if let payload = obj["payload"] as? [String: Any],
               let info = payload["info"] as? [String: Any],
               let total = info["total_token_usage"] as? [String: Any] {
                let t = (total["total_tokens"] as? NSNumber)?.intValue ?? 0
                maxSessionTotal = max(maxSessionTotal, t)
            } else if let totalTokens = (obj["total_tokens"] as? NSNumber)?.intValue {
                sumIncremental += max(0, totalTokens)
            }
        }

        return max(maxSessionTotal, sumIncremental)
    }

    private static func recentJsonlFiles(in directory: URL, limit: Int) -> [URL] {
        guard FileManager.default.fileExists(atPath: directory.path),
              let enumerator = FileManager.default.enumerator(
                  at: directory,
                  includingPropertiesForKeys: [.contentModificationDateKey],
                  options: [.skipsHiddenFiles]
              )
        else { return [] }

        var pairs: [(url: URL, date: Date)] = []
        for case let fileURL as URL in enumerator {
            guard fileURL.pathExtension.lowercased() == "jsonl" else { continue }
            let vals = try? fileURL.resourceValues(forKeys: [.contentModificationDateKey])
            pairs.append((fileURL, vals?.contentModificationDate ?? .distantPast))
        }

        pairs.sort { $0.date > $1.date }
        return Array(pairs.prefix(limit).map(\.url))
    }
}
