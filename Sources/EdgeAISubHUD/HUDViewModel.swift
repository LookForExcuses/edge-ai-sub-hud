import Foundation
import SwiftUI
import EdgeHUDCore

enum SettingsTab: Int, CaseIterable, Sendable {
    case catalog = 0
    case liveApis = 1
    case agentSetup = 2

    var title: String {
        switch self {
        case .catalog: return "Мои нейросети и панель"
        case .liveApis: return "Живые API"
        case .agentSetup: return "Настройка через агента"
        }
    }
}

@MainActor
final class HUDViewModel: ObservableObject {
    @Published var plans: [SubscriptionPlan]
    @Published var currency: CurrencyCode
    @Published var isDemo: Bool

    // Top Menu Bar ("верхний док") animated dropdown HUD state
    @Published var isHoveringHUD: Bool = false
    @Published var isDockPinned: Bool = false
    @Published var ringsRevealProgress: Double = 0.0
    @Published var capsuleCenterInPanelX: CGFloat = 360.0
    @Published var caretOffsetX: CGFloat = 0.0
    @Published var hoveredPlanId: String? = nil
    @Published var selectedPlanId: String? = nil

    @Published var telemetry: LocalCLITelemetry? = nil
    @Published var isSyncingApis: Bool = false
    @Published var apiStatusMessage: String? = nil

    // Unified Dark Settings Window state (kept without @State macro dependency)
    @Published var settingsTab: SettingsTab = .catalog
    @Published var customName: String = ""
    @Published var customProvider: ProviderKind = .custom
    @Published var customKind: PlanKind = .subscription
    @Published var customPriceText: String = "20"
    @Published var customLimitText: String = "100"
    @Published var customBillingDate: String = "2027-01-15"
    @Published var apiKeyDrafts: [String: String] = [:]
    @Published var apiEnvRefDrafts: [String: String] = [:]
    @Published var copiedAgentPrompt: Bool = false

    let store: HUDConfigStore
    let secretsStore: SecretsStore
    var onOpenSettingsWindow: ((SettingsTab) -> Void)?
    var onMenuBarIconNeedsRefresh: (([SubscriptionPlan]) -> Void)?
    var onPresentMenuBarCapsule: (() -> Void)?

    private var lastKnownConfigModDate: Date?
    private var configWatchTimer: Timer?
    private var antigravityRefreshTimer: Timer?

    init(
        store: HUDConfigStore = HUDConfigStore(),
        secretsStore: SecretsStore = SecretsStore()
    ) {
        self.store = store
        self.secretsStore = secretsStore
        let loaded = store.load()
        self.plans = loaded.plans
        self.currency = loaded.currency
        self.isDemo = loaded.isDemo
        self.lastKnownConfigModDate = store.modificationDate()
        preloadSecretDrafts()
        rescanLocalTelemetryAsync()
        syncAntigravityPlansIfPresent()
        startConfigWatcher()
        startAntigravityAutoSyncTimer()
    }

    var isDockExpanded: Bool {
        isHoveringHUD || isDockPinned
    }

    var dockPlans: [SubscriptionPlan] {
        Array(plans.filter { $0.showInDock }.prefix(6))
    }

    var estimatedCapsuleWidth: CGFloat {
        let count = dockPlans.count
        if count == 0 {
            return 276
        }
        return min(640, max(220, CGFloat(count) * 74 + 126))
    }

    var activeCalloutPlan: SubscriptionPlan? {
        guard isDockExpanded else { return nil }
        let visible = dockPlans
        if let hoveredPlanId, let match = visible.first(where: { $0.id == hoveredPlanId }) {
            return match
        }
        if let selectedPlanId, let match = visible.first(where: { $0.id == selectedPlanId }) {
            return match
        }
        return visible.first(where: { $0.isPinned })
    }

    var totals: TotalsSummary {
        TotalsSummary.calculate(from: plans)
    }

    func setHoveredHUD(_ hovered: Bool) {
        guard isHoveringHUD != hovered else { return }
        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
            isHoveringHUD = hovered
            if hovered {
                ringsRevealProgress = 1.0
            } else if !isDockPinned {
                ringsRevealProgress = 0.0
                hoveredPlanId = nil
                selectedPlanId = nil
            }
        }
    }

    func expandPinned() {
        withAnimation(.spring(response: 0.36, dampingFraction: 0.76)) {
            isDockPinned = true
            isHoveringHUD = true
            ringsRevealProgress = 1.0
        }
    }

    func collapseCompletely() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
            isDockPinned = false
            isHoveringHUD = false
            ringsRevealProgress = 0.0
            hoveredPlanId = nil
            selectedPlanId = nil
        }
    }

    func toggleDockPin() {
        withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
            isDockPinned.toggle()
        }
    }

    func openSettingsWindow(tab: SettingsTab = .catalog) {
        settingsTab = tab
        onOpenSettingsWindow?(tab)
    }

    func selectRing(_ id: String) {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.80)) {
            isDockPinned = true
            ringsRevealProgress = 1.0
            selectedPlanId = (selectedPlanId == id) ? nil : id
        }
    }

    func setHoveredRing(_ id: String?) {
        withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
            hoveredPlanId = id
        }
    }

    func togglePin(planId: String) {
        plans = plans.map { plan in
            var copy = plan
            if copy.id == planId {
                copy.isPinned.toggle()
            }
            return copy
        }
        isDemo = false
        persist()
    }

    func togglePause(planId: String) {
        plans = plans.map { plan in
            var copy = plan
            if copy.id == planId {
                copy.isPaused.toggle()
            }
            return copy
        }
        isDemo = false
        persist()
    }

    func toggleShowInDock(planId: String) {
        plans = plans.map { plan in
            var copy = plan
            if copy.id == planId {
                copy.showInDock.toggle()
            }
            return copy
        }
        isDemo = false
        persist()
    }

    func movePlan(id: String, offset: Int) {
        guard let idx = plans.firstIndex(where: { $0.id == id }) else { return }
        let target = idx + offset
        guard target >= 0, target < plans.count else { return }
        plans.swapAt(idx, target)
        isDemo = false
        persist()
    }

    func clearMockPlans() {
        plans = []
        isDemo = false
        selectedPlanId = nil
        hoveredPlanId = nil
        persist()
    }

    func hasPreset(_ presetId: String) -> Bool {
        plans.contains { $0.id == presetId }
    }

    func togglePreset(_ preset: CatalogPreset) {
        if hasPreset(preset.id) {
            plans.removeAll { $0.id == preset.id }
            if selectedPlanId == preset.id {
                selectedPlanId = nil
            }
        } else {
            if isDemo {
                plans.removeAll()
            }
            var plan = preset.makePlan()
            plan.showInDock = true
            if preset.provider.supportsLiveApi && preset.kind == .apiBudget {
                plan.liveApiEnabled = true
                plan.secretRef = preset.id
            } else if preset.provider == .antigravity {
                plan.liveApiEnabled = true
            }
            plans.append(plan)
            selectedPlanId = plan.id
        }
        isDemo = false
        persist()
        if preset.provider == .antigravity {
            syncAntigravityPlansIfPresent()
        }
    }

    func addCustomPlan() {
        let clean = customName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let price = Double(customPriceText) ?? 20
        let limit = max(1, Double(customLimitText) ?? 100)
        let plan = SubscriptionPlan(
            id: "\(customProvider.rawValue)-\(Int(Date().timeIntervalSince1970))",
            name: clean,
            provider: customProvider,
            kind: customKind,
            priceMonthlyUsd: price,
            usedAmount: 0,
            limitAmount: limit,
            quotaWindowLabel: customKind == .apiBudget ? "API лимит" : "Месячный лимит",
            nextBillingDate: customBillingDate,
            liveApiEnabled: customKind == .apiBudget && customProvider.supportsLiveApi
        )
        plans.append(plan)
        selectedPlanId = plan.id
        customName = ""
        isDemo = false
        persist()
    }

    func updatePlan(_ updated: SubscriptionPlan) {
        if let idx = plans.firstIndex(where: { $0.id == updated.id }) {
            plans[idx] = updated
            isDemo = false
            persist()
        }
    }

    func deletePlan(id: String) {
        plans.removeAll { $0.id == id }
        if selectedPlanId == id {
            selectedPlanId = nil
        }
        isDemo = false
        persist()
    }

    func setCurrency(_ newCurrency: CurrencyCode) {
        currency = newCurrency
        persist()
    }

    func resetToDemo() {
        plans = HUDConfigPayload.demo.plans
        currency = .usd
        isDemo = true
        persist()
    }

    func saveApiSecretAndSync(for planId: String) {
        guard let idx = plans.firstIndex(where: { $0.id == planId }) else { return }
        let envRef = (apiEnvRefDrafts[planId] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let rawKey = (apiKeyDrafts[planId] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        if !envRef.isEmpty {
            plans[idx].secretRef = envRef.hasPrefix("env:") ? envRef : "env:\(envRef)"
        } else if !rawKey.isEmpty {
            try? secretsStore.saveSecret(id: planId, value: rawKey)
            plans[idx].secretRef = planId
        }
        plans[idx].liveApiEnabled = true
        isDemo = false
        persist()
        syncSinglePlan(planId: planId)
    }

    func syncSinglePlan(planId: String) {
        guard let plan = plans.first(where: { $0.id == planId }) else { return }
        if plan.provider == .antigravity {
            syncAntigravityPlansIfPresent()
            return
        }
        guard let apiKey = secretsStore.resolveSecret(ref: plan.secretRef ?? plan.id) else {
            apiStatusMessage = "Для \(plan.name) не задан API-ключ."
            return
        }
        isSyncingApis = true
        apiStatusMessage = "Синхронизация \(plan.name)..."

        Task {
            do {
                let snapshot = try await LiveAPIFetcher.fetchUsage(for: plan, apiKey: apiKey)
                if let idx = plans.firstIndex(where: { $0.id == planId }) {
                    plans[idx].usedAmount = snapshot.usedUsd
                    plans[idx].limitAmount = snapshot.limitUsd
                    plans[idx].priceMonthlyUsd = snapshot.limitUsd
                    plans[idx].lastSyncedIso = ISO8601DateFormatter().string(from: Date())
                    plans[idx].lastSyncError = nil
                    persist()
                }
                apiStatusMessage = "\(plan.name): синхронизировано ($\(String(format: "%.2f", snapshot.usedUsd)) / $\(String(format: "%.2f", snapshot.limitUsd)))"
            } catch {
                if let idx = plans.firstIndex(where: { $0.id == planId }) {
                    plans[idx].lastSyncError = error.localizedDescription
                    persist()
                }
                apiStatusMessage = "\(plan.name): \(error.localizedDescription)"
            }
            isSyncingApis = false
        }
    }

    func syncAllLiveAPIs() {
        let hasAntigravity = plans.contains { $0.provider == .antigravity }
        let apiTargets = plans.filter { $0.liveApiEnabled && $0.provider.supportsLiveApi }
        guard hasAntigravity || !apiTargets.isEmpty else {
            apiStatusMessage = "Нет подключённых API-балансов. Выберите Antigravity, OpenRouter, DeepSeek, OpenAI Admin или Anthropic Admin."
            return
        }
        if hasAntigravity {
            syncAntigravityPlansIfPresent()
        }
        for plan in apiTargets {
            syncSinglePlan(planId: plan.id)
        }
    }

    func syncAntigravityPlansIfPresent() {
        guard plans.contains(where: { $0.provider == .antigravity }) else { return }
        isSyncingApis = true
        apiStatusMessage = "Запрос квоты Antigravity (agy usage)..."

        Task {
            do {
                let report = try await AntigravityUsageFetcher.fetchQuota()
                let nowIso = ISO8601DateFormatter().string(from: Date())
                for idx in plans.indices where plans[idx].provider == .antigravity {
                    let isThirdParty = plans[idx].id.contains("3p")
                        || plans[idx].name.lowercased().contains("claude")
                        || plans[idx].name.lowercased().contains("gpt")
                    let bucket = isThirdParty ? (report.thirdParty ?? report.gemini) : (report.gemini ?? report.thirdParty)
                    if let bucket {
                        plans[idx].usedAmount = bucket.primaryUsedPercent
                        plans[idx].limitAmount = 100.0
                        plans[idx].quotaWindowLabel = bucket.summaryLabel
                        plans[idx].nextBillingDate = bucket.primaryResetDateShort
                        plans[idx].lastSyncedIso = nowIso
                        plans[idx].lastSyncError = nil
                    }
                }
                persist()
                apiStatusMessage = "Antigravity: квота обновлена через agy usage."
            } catch {
                for idx in plans.indices where plans[idx].provider == .antigravity {
                    plans[idx].lastSyncError = error.localizedDescription
                }
                persist()
                apiStatusMessage = "Antigravity: \(error.localizedDescription)"
            }
            isSyncingApis = false
        }
    }

    private func startAntigravityAutoSyncTimer() {
        antigravityRefreshTimer = Timer.scheduledTimer(withTimeInterval: 180, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.syncAntigravityPlansIfPresent()
            }
        }
    }

    func rescanLocalTelemetryAsync() {
        Task.detached(priority: .utility) {
            let result = LocalUsageScanner.scanDefaultLocations()
            await MainActor.run { [weak self] in
                self?.telemetry = result
            }
        }
    }

    func agentPromptText() -> String {
        AgentSetupGenerator.buildPrompt(
            configPath: store.configURL.path,
            secretsPath: secretsStore.secretsURL.path
        )
    }

    func persist() {
        try? store.save(HUDConfigPayload(currency: currency, isDemo: isDemo, plans: plans))
        lastKnownConfigModDate = store.modificationDate()
        onMenuBarIconNeedsRefresh?(plans)
    }

    private func preloadSecretDrafts() {
        let secrets = secretsStore.loadAll()
        for plan in plans {
            if let ref = plan.secretRef, ref.hasPrefix("env:") {
                apiEnvRefDrafts[plan.id] = ref
            } else if let val = secrets[plan.secretRef ?? plan.id] {
                apiKeyDrafts[plan.id] = val
            }
        }
    }

    private func startConfigWatcher() {
        configWatchTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.reloadIfConfigChangedExternally()
            }
        }
    }

    private func reloadIfConfigChangedExternally() {
        guard let currentMod = store.modificationDate() else { return }
        if lastKnownConfigModDate == nil || currentMod > lastKnownConfigModDate! {
            lastKnownConfigModDate = currentMod
            let loaded = store.load()
            plans = loaded.plans
            currency = loaded.currency
            isDemo = loaded.isDemo
            preloadSecretDrafts()
            onMenuBarIconNeedsRefresh?(plans)
        }
    }
}
