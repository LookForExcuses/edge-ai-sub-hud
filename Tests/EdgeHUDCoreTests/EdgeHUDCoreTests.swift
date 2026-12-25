import Foundation
import Testing
@testable import EdgeHUDCore

@Suite("EdgeHUDCore Tests")
struct EdgeHUDCoreTests {
    @Test("Subscription percent clamping and zero limit safety")
    func percentCalculation() {
        let normal = SubscriptionPlan(
            id: "a",
            name: "Claude Max",
            provider: .anthropic,
            kind: .subscription,
            priceMonthlyUsd: 100,
            usedAmount: 73,
            limitAmount: 100,
            quotaWindowLabel: "5h",
            nextBillingDate: "2027-01-01"
        )
        #expect(normal.clampedPercent == 73)
        #expect(normal.spentUsd == 73)
        #expect(normal.remainingUsd == 27)

        let zero = SubscriptionPlan(
            id: "z",
            name: "Zero",
            provider: .custom,
            kind: .subscription,
            priceMonthlyUsd: 20,
            usedAmount: 10,
            limitAmount: 0,
            quotaWindowLabel: "m",
            nextBillingDate: "2027-01-01"
        )
        #expect(zero.clampedPercent == 0)

        let over = SubscriptionPlan(
            id: "o",
            name: "Over",
            provider: .openai,
            kind: .apiBudget,
            priceMonthlyUsd: 20,
            usedAmount: 45,
            limitAmount: 30,
            quotaWindowLabel: "m",
            nextBillingDate: "2027-01-01"
        )
        #expect(over.clampedPercent == 100)
        #expect(over.spentUsd == 45)
        #expect(over.remainingUsd == 0)
    }

    @Test("Totals exclude paused plans")
    func totalsCalculation() {
        let plans = [
            SubscriptionPlan(
                id: "1",
                name: "Active",
                provider: .anthropic,
                kind: .subscription,
                priceMonthlyUsd: 100,
                usedAmount: 50,
                limitAmount: 100,
                quotaWindowLabel: "5h",
                nextBillingDate: "2027-01-01"
            ),
            SubscriptionPlan(
                id: "2",
                name: "Paused",
                provider: .openai,
                kind: .subscription,
                priceMonthlyUsd: 20,
                usedAmount: 80,
                limitAmount: 100,
                quotaWindowLabel: "w",
                nextBillingDate: "2027-01-01",
                isPaused: true
            ),
        ]
        let totals = TotalsSummary.calculate(from: plans)
        #expect(totals.activeCount == 1)
        #expect(totals.pausedCount == 1)
        #expect(totals.monthlyBudgetUsd == 100)
        #expect(totals.spentUsd == 50)
        #expect(totals.remainingUsd == 50)
        #expect(totals.averagePercent == 50)
    }

    @Test("Currency formatting across USD, EUR, RUB")
    func currencyFormatting() {
        #expect(CurrencyCode.usd.format(usdAmount: 10) == "$10.00")
        #expect(CurrencyCode.eur.format(usdAmount: 10) == "€9.20")
        #expect(CurrencyCode.rub.format(usdAmount: 10) == "980 ₽")
    }

    @Test("Claude and Codex JSONL parsing")
    func jsonlParsing() {
        let claudeSample = """
        {"type":"assistant","message":{"usage":{"input_tokens":1200,"output_tokens":300,"cache_read_input_tokens":5000}}}
        not valid json
        {"usage":{"input_tokens":800,"output_tokens":100}}
        """
        let claude = LocalUsageScanner.parseClaudeJsonl(claudeSample)
        #expect(claude.inputTokens == 2000)
        #expect(claude.outputTokens == 400)
        #expect(claude.cacheReadTokens == 5000)

        let codexSample = """
        {"type":"event_msg","payload":{"info":{"total_token_usage":{"total_tokens":14500}}}}
        """
        #expect(LocalUsageScanner.parseCodexJsonl(codexSample) == 14500)
    }

    @Test("Config store and Secrets store persistence")
    func configAndSecretsRoundTrip() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("edge-hud-test-\(UUID().uuidString)")
        let fileURL = tempDir.appendingPathComponent("config.json")
        let secretsURL = tempDir.appendingPathComponent("secrets.json")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = HUDConfigStore(configURL: fileURL)
        #expect(store.load().isDemo == true)

        var custom = HUDConfigPayload.demo
        custom.currency = .eur
        custom.isDemo = false
        try store.save(custom)

        let reloaded = store.load()
        #expect(reloaded.isDemo == false)
        #expect(reloaded.currency == .eur)
        #expect(reloaded.plans.allSatisfy { $0.showInDock })

        let secrets = SecretsStore(secretsURL: secretsURL)
        try secrets.saveSecret(id: "openrouter-api", value: "sk-or-test-123")
        #expect(secrets.resolveSecret(ref: "openrouter-api") == "sk-or-test-123")
        #expect(secrets.resolveSecret(ref: "env:PATH") != nil)
    }

    @Test("Live API parsers for OpenRouter, DeepSeek, OpenAI, Anthropic")
    func liveApiParsers() throws {
        let orData = #"{"data":{"total_credits":50.0,"total_usage":12.345}}"#.data(using: .utf8)!
        let orSnap = try LiveAPIFetcher.parseOpenRouterCredits(orData)
        #expect(orSnap.usedUsd == 12.35)
        #expect(orSnap.limitUsd == 50.0)

        let dsData = #"{"is_available":true,"balance_infos":[{"currency":"USD","total_balance":"14.20"}]}"#.data(using: .utf8)!
        let dsSnap = try LiveAPIFetcher.parseDeepSeekBalance(dsData, fallbackBudgetUsd: 20.0)
        #expect(dsSnap.limitUsd == 20.0)
        #expect(dsSnap.usedUsd == 5.8)

        let oaiData = #"{"data":[{"results":[{"amount":{"value":3.25}},{"amount":{"value":"1.75"}}]}]}"#.data(using: .utf8)!
        let oaiSnap = try LiveAPIFetcher.parseOpenAICosts(oaiData, budgetUsd: 25.0)
        #expect(oaiSnap.usedUsd == 5.0)
        #expect(oaiSnap.limitUsd == 25.0)

        let antData = #"{"data":[{"results":[{"amount":"450"},{"amount":150}]}]}"#.data(using: .utf8)!
        let antSnap = try LiveAPIFetcher.parseAnthropicCosts(antData, budgetUsd: 30.0)
        #expect(antSnap.usedUsd == 6.0)
        #expect(antSnap.limitUsd == 30.0)
    }

    @Test("Agent prompt generator includes config and secrets paths")
    func agentPromptContainsPaths() {
        let prompt = AgentSetupGenerator.buildPrompt(
            configPath: "/tmp/conf.json",
            secretsPath: "/tmp/sec.json"
        )
        #expect(prompt.contains("/tmp/conf.json"))
        #expect(prompt.contains("/tmp/sec.json"))
        #expect(CatalogPreset.all.count >= 10)
    }

    @Test("Dock popover placement anchors above bottom Dock and clamps inside screen")
    func dockPopoverPlacement() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let visibleBottomDock = CGRect(x: 0, y: 78, width: 1440, height: 797)

        #expect(DockPopoverPlacement.detectDockPosition(screenFrame: screen, visibleFrame: visibleBottomDock) == .bottom)
        #expect(DockPopoverPlacement.isPointInDockStrip(CGPoint(x: 680, y: 40), screenFrame: screen, visibleFrame: visibleBottomDock))
        #expect(!DockPopoverPlacement.isPointInDockStrip(CGPoint(x: 680, y: 450), screenFrame: screen, visibleFrame: visibleBottomDock))

        let centered = DockPopoverPlacement.computeFrame(
            popoverSize: CGSize(width: 600, height: 420),
            screenFrame: screen,
            visibleFrame: visibleBottomDock,
            anchorPoint: nil
        )
        #expect(centered.minY == 92)
        #expect(abs(centered.midX - 720) < 0.01)

        let rightClickClamped = DockPopoverPlacement.computeFrame(
            popoverSize: CGSize(width: 600, height: 420),
            screenFrame: screen,
            visibleFrame: visibleBottomDock,
            anchorPoint: CGPoint(x: 1420, y: 40)
        )
        #expect(rightClickClamped.maxX == 1426)

        let visibleLeftDock = CGRect(x: 72, y: 0, width: 1368, height: 875)
        #expect(DockPopoverPlacement.detectDockPosition(screenFrame: screen, visibleFrame: visibleLeftDock) == .left)
        let leftAnchored = DockPopoverPlacement.computeFrame(
            popoverSize: CGSize(width: 600, height: 420),
            screenFrame: screen,
            visibleFrame: visibleLeftDock,
            anchorPoint: CGPoint(x: 36, y: 400)
        )
        #expect(leftAnchored.minX == 86)

        let topPlacement = DockPopoverPlacement.computeTopMenuBarPlacement(
            panelSize: CGSize(width: 720, height: 340),
            estimatedCapsuleWidth: 240,
            statusButtonRect: CGRect(x: 1320, y: 878, width: 28, height: 22),
            visibleFrame: visibleBottomDock
        )
        #expect(topPlacement.panelFrame.maxX <= visibleBottomDock.maxX - 10)
        #expect(topPlacement.panelFrame.maxY <= visibleBottomDock.maxY)
        #expect(topPlacement.capsuleCenterInPanelX > 360)
    }

    @Test("Antigravity CLI JSON usage parsing")
    func antigravityUsageParsing() throws {
        let json = """
        {
          "status": "SUCCESS",
          "command": {
            "name": "usage",
            "data": {
              "groups": [
                {
                  "name": "Gemini Models",
                  "buckets": [
                    {"id": "gemini-weekly", "window": "weekly", "remaining_fraction": 0.90, "reset_time": "2026-12-27T06:23:54Z"},
                    {"id": "gemini-5h", "window": "5h", "remaining_fraction": 0.60, "reset_time": "2026-12-25T10:56:11Z"}
                  ]
                },
                {
                  "name": "Claude and GPT models",
                  "buckets": [
                    {"id": "3p-weekly", "window": "weekly", "remaining_fraction": 0.38, "reset_time": "2026-12-27T14:19:07Z"},
                    {"id": "3p-5h", "window": "5h", "remaining_fraction": 1.0}
                  ]
                }
              ]
            }
          }
        }
        """.data(using: .utf8)!

        let report = try AntigravityUsageParser.parse(data: json)
        let gemini = try #require(report.gemini)
        #expect(Int(gemini.usedFiveHourPercent ?? -1) == 40)
        #expect(Int(gemini.usedWeeklyPercent ?? -1) == 10)
        #expect(gemini.primaryUsedPercent == 40.0)
        #expect(gemini.summaryLabel == "5ч: 40% · Нед: 10%")
        #expect(gemini.primaryResetDateShort == "2026-12-25")

        let tp = try #require(report.thirdParty)
        #expect(Int(tp.usedWeeklyPercent ?? -1) == 62)
        #expect(tp.primaryUsedPercent == 62.0)
        #expect(tp.summaryLabel == "5ч: 0% · Нед: 62%")
        #expect(tp.primaryResetDateShort == "2026-12-27")
    }
}
