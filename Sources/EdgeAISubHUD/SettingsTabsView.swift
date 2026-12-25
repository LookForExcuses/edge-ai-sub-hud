import AppKit
import SwiftUI
import EdgeHUDCore

struct DockSettingsRootView: View {
    @ObservedObject var viewModel: HUDViewModel

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                if let dockImg = AppAssetLoader.appDockIcon() {
                    Image(nsImage: dockImg)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 28, height: 28)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }

                Picker("Раздел", selection: $viewModel.settingsTab) {
                    ForEach(SettingsTab.allCases, id: \.self) { tab in
                        Text(tab.title).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 480)

                Spacer()

                Picker("Валюта", selection: Binding(
                    get: { viewModel.currency },
                    set: { viewModel.setCurrency($0) }
                )) {
                    ForEach(CurrencyCode.allCases, id: \.self) { code in
                        Text(code.rawValue).tag(code)
                    }
                }
                .labelsHidden()
                .frame(width: 82)
            }
            .padding(16)
            .background(Color(hex: "#0B0D12"))

            Divider().overlay(Color.white.opacity(0.10))

            Group {
                switch viewModel.settingsTab {
                case .catalog:
                    SubscriptionsCatalogTab(viewModel: viewModel)
                case .liveApis:
                    LiveAPIConnectionsTab(viewModel: viewModel)
                case .agentSetup:
                    AgentAutoSetupTab(viewModel: viewModel)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(hex: "#0B0D12"))
        }
        .frame(minWidth: 740, minHeight: 540)
        .preferredColorScheme(.dark)
    }
}

struct SubscriptionsCatalogTab: View {
    @ObservedObject var viewModel: HUDViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if viewModel.isDemo {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Сейчас загружен демонстрационный набор")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                            Text("Нажмите на нужные нейросети ниже, чтобы заменить демо на ваши реальные подписки, или очистите список.")
                                .font(.system(size: 12))
                                .foregroundStyle(Color(hex: "#CBD5E1"))
                        }
                        Spacer()
                        Button("Очистить моки") {
                            viewModel.clearMockPlans()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.orange.opacity(0.16)))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.orange.opacity(0.45), lineWidth: 1))
                }

                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Выберите ваши нейросети")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("Нажмите на карточку, чтобы добавить или убрать модель. В виджете отображаются отмеченные переключателем «На панели» (до 6 штук).")
                            .font(.system(size: 12))
                            .foregroundStyle(Color(hex: "#A3ADC2"))
                    }
                    Spacer()
                    if !viewModel.plans.isEmpty {
                        Button("Очистить всё") {
                            viewModel.clearMockPlans()
                        }
                        .buttonStyle(.bordered)
                    }
                    Button("Загрузить демо") {
                        viewModel.resetToDemo()
                    }
                    .buttonStyle(.bordered)
                    Button("Готово") {
                        NSApp.keyWindow?.orderOut(nil)
                        viewModel.onPresentMenuBarCapsule?()
                    }
                    .buttonStyle(.borderedProminent)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 225), spacing: 10)], spacing: 10) {
                    ForEach(CatalogPreset.all) { preset in
                        let selected = viewModel.hasPreset(preset.id)
                        Button {
                            viewModel.togglePreset(preset)
                        } label: {
                            HStack(spacing: 10) {
                                ZStack {
                                    Circle()
                                        .fill(Color(hex: "#141821"))
                                        .frame(width: 40, height: 40)
                                    Circle()
                                        .stroke(Color(hex: preset.provider.defaultHexColor).opacity(0.85), lineWidth: 1.8)
                                        .frame(width: 40, height: 40)
                                    ProviderGlyph(provider: preset.provider, size: 20)
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(preset.title)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(.white)
                                    Text(preset.subtitle)
                                        .font(.system(size: 11))
                                        .foregroundStyle(Color(hex: "#A3ADC2"))
                                        .lineLimit(1)
                                }

                                Spacer()

                                Image(systemName: selected ? "checkmark.circle.fill" : "plus.circle")
                                    .font(.system(size: 18))
                                    .foregroundStyle(selected ? Color(hex: "#34D399") : Color(hex: "#A3ADC2"))
                            }
                            .padding(10)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(selected ? Color.white.opacity(0.11) : Color.white.opacity(0.05))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(selected ? Color(hex: preset.provider.defaultHexColor).opacity(0.75) : Color.white.opacity(0.10), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Divider().overlay(Color.white.opacity(0.10))

                VStack(alignment: .leading, spacing: 10) {
                    Text("Мои сервисы (\(viewModel.plans.count)) · На панели сейчас: \(viewModel.dockPlans.count)/6")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)

                    if viewModel.plans.isEmpty {
                        Text("Пока нет ни одной выбранной нейросети. Нажмите на карточки выше или добавьте свой сервис ниже.")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Color(hex: "#A3ADC2"))
                            .padding(.vertical, 6)
                    } else {
                        ForEach(Array(viewModel.plans.enumerated()), id: \.element.id) { index, plan in
                            PlanInlineRow(
                                plan: plan,
                                canMoveUp: index > 0,
                                canMoveDown: index < viewModel.plans.count - 1,
                                onUpdate: { updated in viewModel.updatePlan(updated) },
                                onToggleDock: { viewModel.toggleShowInDock(planId: plan.id) },
                                onMoveUp: { viewModel.movePlan(id: plan.id, offset: -1) },
                                onMoveDown: { viewModel.movePlan(id: plan.id, offset: 1) },
                                onDelete: { viewModel.deletePlan(id: plan.id) }
                            )
                        }
                    }
                }

                Divider().overlay(Color.white.opacity(0.10))

                VStack(alignment: .leading, spacing: 10) {
                    Text("Добавить свой сервис или модель")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)

                    HStack(spacing: 8) {
                        TextField("Название (например: Midjourney)", text: $viewModel.customName)
                            .textFieldStyle(.roundedBorder)

                        Picker("Провайдер", selection: $viewModel.customProvider) {
                            ForEach(ProviderKind.allCases, id: \.self) { p in
                                Text(p.displayName).tag(p)
                            }
                        }
                        .frame(width: 170)

                        TextField("$/мес", text: $viewModel.customPriceText)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 72)

                        TextField("ГГГГ-ММ-ДД", text: $viewModel.customBillingDate)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 112)

                        Button("Добавить") {
                            viewModel.addCustomPlan()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            }
            .padding(20)
        }
    }
}

private struct PlanInlineRow: View {
    let plan: SubscriptionPlan
    let canMoveUp: Bool
    let canMoveDown: Bool
    let onUpdate: (SubscriptionPlan) -> Void
    let onToggleDock: () -> Void
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(Color(hex: "#141821"))
                    .frame(width: 30, height: 30)
                Circle()
                    .stroke(Color(hex: plan.colorHex), lineWidth: 1.5)
                    .frame(width: 30, height: 30)
                ProviderGlyph(provider: plan.provider, size: 15)
            }

            Text(plan.name)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 126, alignment: .leading)
                .lineLimit(1)

            Button(action: onToggleDock) {
                Text(plan.showInDock ? "На панели" : "Скрыто")
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(plan.showInDock ? Color(hex: "#34D399").opacity(0.22) : Color.white.opacity(0.08))
                    )
                    .foregroundStyle(plan.showInDock ? Color(hex: "#34D399") : Color(hex: "#A3ADC2"))
            }
            .buttonStyle(.plain)
            .help("Показывать или скрывать эту модель в виджете")

            HStack(spacing: 3) {
                Text("$:")
                    .font(.caption)
                    .foregroundStyle(Color(hex: "#A3ADC2"))
                TextField("20", value: Binding(
                    get: { plan.priceMonthlyUsd },
                    set: { val in
                        var copy = plan
                        copy.priceMonthlyUsd = max(0, val)
                        onUpdate(copy)
                    }
                ), format: .number)
                .textFieldStyle(.roundedBorder)
                .frame(width: 56)
            }

            HStack(spacing: 3) {
                Text("Расх:")
                    .font(.caption)
                    .foregroundStyle(Color(hex: "#A3ADC2"))
                TextField("0", value: Binding(
                    get: { plan.usedAmount },
                    set: { val in
                        var copy = plan
                        copy.usedAmount = max(0, val)
                        onUpdate(copy)
                    }
                ), format: .number)
                .textFieldStyle(.roundedBorder)
                .frame(width: 56)
            }

            HStack(spacing: 3) {
                Text("Лим:")
                    .font(.caption)
                    .foregroundStyle(Color(hex: "#A3ADC2"))
                TextField("100", value: Binding(
                    get: { plan.limitAmount },
                    set: { val in
                        var copy = plan
                        copy.limitAmount = max(1, val)
                        onUpdate(copy)
                    }
                ), format: .number)
                .textFieldStyle(.roundedBorder)
                .frame(width: 56)
            }

            Spacer()

            HStack(spacing: 2) {
                Button(action: onMoveUp) {
                    Image(systemName: "chevron.up")
                }
                .disabled(!canMoveUp)
                .buttonStyle(.borderless)

                Button(action: onMoveDown) {
                    Image(systemName: "chevron.down")
                }
                .disabled(!canMoveDown)
                .buttonStyle(.borderless)
            }

            Toggle("Пауза", isOn: Binding(
                get: { plan.isPaused },
                set: { paused in
                    var copy = plan
                    copy.isPaused = paused
                    onUpdate(copy)
                }
            ))
            .toggleStyle(.checkbox)

            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }
}

struct LiveAPIConnectionsTab: View {
    @ObservedObject var viewModel: HUDViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Подключение живых API биллинга")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                        Text("Ключи сохраняются локально в ~/.edge-ai-sub-hud.secrets.json (права 0600) или читаются из env-переменных (например env:OPENROUTER_API_KEY).")
                            .font(.system(size: 12))
                            .foregroundStyle(Color(hex: "#A3ADC2"))
                    }
                    Spacer()
                    Button("Синхронизировать все") {
                        viewModel.syncAllLiveAPIs()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(viewModel.isSyncingApis)
                }

                if let msg = viewModel.apiStatusMessage {
                    Text(msg)
                        .font(.callout)
                        .foregroundStyle(.white)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.blue.opacity(0.18)))
                }

                let agyPlans = viewModel.plans.filter { $0.provider == .antigravity }
                if !agyPlans.isEmpty {
                    ForEach(agyPlans) { plan in
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(Color(hex: "#141821"))
                                    .frame(width: 28, height: 28)
                                ProviderGlyph(provider: .antigravity, size: 15)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(plan.name)
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                Text("Автосинхронизация через официальный agy usage --json · \(plan.quotaWindowLabel)")
                                    .font(.caption)
                                    .foregroundStyle(Color(hex: "#A3ADC2"))
                            }
                            Spacer()
                            Text("\(plan.clampedPercent)%")
                                .font(.headline.monospacedDigit())
                                .foregroundStyle(Color(hex: plan.colorHex))
                            Button("Обновить") {
                                viewModel.syncSinglePlan(planId: plan.id)
                            }
                            .buttonStyle(.bordered)
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.05)))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.08), lineWidth: 1))
                    }
                }

                let apiPlans = viewModel.plans.filter { $0.provider.supportsLiveApi }
                if apiPlans.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("В вашем списке пока нет провайдеров с поддержкой живого API (OpenRouter, DeepSeek, OpenAI Admin, Anthropic Admin).")
                            .foregroundStyle(Color(hex: "#CBD5E1"))
                        Button("Добавить OpenRouter API") {
                            if let preset = CatalogPreset.all.first(where: { $0.id == "openrouter-api" }) {
                                viewModel.togglePreset(preset)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.05)))
                } else {
                    ForEach(apiPlans) { plan in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                ZStack {
                                    Circle()
                                        .fill(Color(hex: "#141821"))
                                        .frame(width: 28, height: 28)
                                    ProviderGlyph(provider: plan.provider, size: 15)
                                }
                                Text(plan.name)
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                Spacer()
                                Text("Сейчас: \(viewModel.currency.format(usdAmount: plan.spentUsd)) / \(viewModel.currency.format(usdAmount: plan.budgetUsd))")
                                    .font(.callout.monospacedDigit())
                                    .foregroundStyle(Color(hex: "#CBD5E1"))
                            }

                            Text(plan.provider.apiKeyHint)
                                .font(.caption)
                                .foregroundStyle(Color(hex: "#A3ADC2"))

                            HStack(spacing: 8) {
                                SecureField("Вставьте API-ключ", text: Binding(
                                    get: { viewModel.apiKeyDrafts[plan.id] ?? "" },
                                    set: { viewModel.apiKeyDrafts[plan.id] = $0 }
                                ))
                                .textFieldStyle(.roundedBorder)

                                TextField("или env:OPENROUTER_API_KEY", text: Binding(
                                    get: { viewModel.apiEnvRefDrafts[plan.id] ?? "" },
                                    set: { viewModel.apiEnvRefDrafts[plan.id] = $0 }
                                ))
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 210)

                                Button("Проверить и подключить") {
                                    viewModel.saveApiSecretAndSync(for: plan.id)
                                }
                                .buttonStyle(.borderedProminent)
                            }

                            if let err = plan.lastSyncError {
                                Text("Последняя ошибка: \(err)")
                                    .font(.caption)
                                    .foregroundStyle(Color(hex: "#FB7185"))
                            } else if let synced = plan.lastSyncedIso {
                                Text("Обновлено: \(synced)")
                                    .font(.caption)
                                    .foregroundStyle(Color(hex: "#34D399"))
                            }
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.05)))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.08), lineWidth: 1))
                    }
                }
            }
            .padding(20)
        }
    }
}

struct AgentAutoSetupTab: View {
    @ObservedObject var viewModel: HUDViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Автонастройка через AI-агента (Claude Code / Codex / Antigravity / Cursor)")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)

                Text("Чтобы не заполнять планы вручную, скопируйте инструкцию ниже и отправьте своему агенту. Агент сам определит установленные CLI и переменные окружения, уточнит ваши подписки и запишет готовый конфиг в \(viewModel.store.configURL.path). Виджет подхватит его автоматически.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(Color(hex: "#CBD5E1"))

                HStack(spacing: 10) {
                    Button {
                        let pb = NSPasteboard.general
                        pb.clearContents()
                        pb.setString(viewModel.agentPromptText(), forType: .string)
                        viewModel.copiedAgentPrompt = true
                    } label: {
                        Text(viewModel.copiedAgentPrompt ? "Скопировано в буфер" : "Скопировать промпт для агента")
                    }
                    .buttonStyle(.borderedProminent)

                    Button("Открыть папку конфига в Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([viewModel.store.configURL])
                    }
                    .buttonStyle(.bordered)
                }

                Text(viewModel.agentPromptText())
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(Color(hex: "#E2E8F0"))
                    .textSelection(.enabled)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: "#141821")))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.14), lineWidth: 1))
            }
            .padding(20)
        }
    }
}
