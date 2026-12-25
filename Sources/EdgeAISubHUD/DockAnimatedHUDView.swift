import SwiftUI
import EdgeHUDCore

struct DockAnimatedHUDRootView: View {
    @ObservedObject var viewModel: HUDViewModel

    var body: some View {
        ZStack(alignment: .top) {
            if viewModel.isDockExpanded {
                VStack(alignment: .center, spacing: 10) {
                    VStack(spacing: 0) {
                        // Upward caret pointing straight at the top Menu Bar dot icon
                        TopMenuBarCaretPointer()
                            .fill(Color(hex: "#0B0D12").opacity(0.95))
                            .frame(width: 16, height: 7)
                            .offset(x: viewModel.caretOffsetX)

                        DockHorizontalCapsuleView(viewModel: viewModel)
                    }
                    .transition(
                        .asymmetric(
                            insertion: .scale(scale: 0.35, anchor: .top)
                                .combined(with: .move(edge: .top))
                                .combined(with: .opacity),
                            removal: .scale(scale: 0.35, anchor: .top)
                                .combined(with: .move(edge: .top))
                                .combined(with: .opacity)
                        )
                    )

                    if let activePlan = viewModel.activeCalloutPlan {
                        DockRingCalloutCard(
                            plan: activePlan,
                            currency: viewModel.currency,
                            telemetry: viewModel.telemetry,
                            isSyncing: viewModel.isSyncingApis,
                            onSyncApi: { viewModel.syncSinglePlan(planId: activePlan.id) },
                            onTogglePin: { viewModel.togglePin(planId: activePlan.id) },
                            onOpenSettings: { viewModel.openSettingsWindow(tab: .catalog) }
                        )
                        .transition(
                            .asymmetric(
                                insertion: .move(edge: .top)
                                    .combined(with: .scale(scale: 0.90, anchor: .top))
                                    .combined(with: .opacity),
                                removal: .move(edge: .top)
                                    .combined(with: .opacity)
                            )
                        )
                    }

                    Spacer(minLength: 0)
                }
                .offset(x: viewModel.capsuleCenterInPanelX - 360.0)
            }
        }
        .padding(.top, 2)
        .frame(width: 720, height: 340, alignment: .top)
        .preferredColorScheme(.dark)
    }
}

private struct TopMenuBarCaretPointer: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

private struct DockHorizontalCapsuleView: View {
    @ObservedObject var viewModel: HUDViewModel

    var body: some View {
        HStack(spacing: 12) {
            if viewModel.dockPlans.isEmpty {
                Button {
                    viewModel.openSettingsWindow(tab: .catalog)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(.white)
                        Text("Выбрать нейросети")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Color.white.opacity(0.10)))
                }
                .buttonStyle(.plain)
            } else {
                HStack(spacing: 12) {
                    ForEach(Array(viewModel.dockPlans.enumerated()), id: \.element.id) { index, plan in
                        AnimatedRingTile(
                            plan: plan,
                            index: index,
                            revealProgress: viewModel.ringsRevealProgress,
                            isHighlighted: viewModel.activeCalloutPlan?.id == plan.id,
                            onSelect: { viewModel.selectRing(plan.id) },
                            onHover: { hovering in viewModel.setHoveredRing(hovering ? plan.id : nil) }
                        )
                    }
                }
            }

            Divider()
                .frame(height: 36)
                .overlay(Color.white.opacity(0.14))

            VStack(spacing: 6) {
                Button {
                    viewModel.openSettingsWindow(tab: .catalog)
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color.white.opacity(0.10)))
                }
                .buttonStyle(.plain)
                .help("Настройки нейросетей, API и агента")

                Button {
                    viewModel.toggleDockPin()
                } label: {
                    Circle()
                        .fill(viewModel.isDockPinned ? Color(hex: "#34D399") : Color.white.opacity(0.85))
                        .frame(width: 10, height: 10)
                        .frame(width: 30, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(viewModel.isDockPinned ? "Открепить (свернётся в верхнее меню)" : "Закрепить открытым")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            Capsule(style: .continuous)
                .fill(Color(hex: "#0B0D12").opacity(0.95))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [Color.white.opacity(0.28), Color.white.opacity(0.08)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: Color.black.opacity(0.45), radius: 22, x: 0, y: 10)
    }
}

private struct AnimatedRingTile: View {
    let plan: SubscriptionPlan
    let index: Int
    let revealProgress: Double
    let isHighlighted: Bool
    let onSelect: () -> Void
    let onHover: (Bool) -> Void

    var body: some View {
        let targetTrim = (CGFloat(plan.clampedPercent) / 100.0) * CGFloat(revealProgress)

        Button(action: onSelect) {
            VStack(spacing: 4) {
                ZStack {
                    if isHighlighted {
                        Circle()
                            .fill(Color(hex: plan.colorHex).opacity(0.22))
                            .frame(width: 58, height: 58)
                    }

                    Circle()
                        .fill(Color(hex: "#141821"))
                        .frame(width: 50, height: 50)

                    Circle()
                        .stroke(Color.white.opacity(0.12), lineWidth: 3.2)
                        .frame(width: 50, height: 50)

                    Circle()
                        .trim(from: 0, to: targetTrim)
                        .stroke(
                            Color(hex: plan.colorHex),
                            style: StrokeStyle(lineWidth: 3.4, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: 50, height: 50)
                        .animation(
                            .spring(response: 0.62, dampingFraction: 0.80)
                                .delay(0.06 + Double(index) * 0.05),
                            value: revealProgress
                        )

                    ProviderGlyph(provider: plan.provider, size: 21)
                        .opacity(plan.isPaused ? 0.40 : 1.0)
                }
                .scaleEffect(isHighlighted ? 1.11 : 1.0)
                .animation(.spring(response: 0.28, dampingFraction: 0.72), value: isHighlighted)

                Text(plan.isPaused ? "Пауза" : "\(plan.clampedPercent)%")
                    .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(isHighlighted ? Color(hex: plan.colorHex) : Color.white.opacity(0.86))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .scaleEffect(revealProgress > 0.1 ? 1.0 : 0.45)
        .opacity(revealProgress > 0.1 ? 1.0 : 0.0)
        .animation(
            .spring(response: 0.38, dampingFraction: 0.72)
                .delay(Double(index) * 0.045),
            value: revealProgress
        )
        .onHover(perform: onHover)
    }
}

private struct DockRingCalloutCard: View {
    let plan: SubscriptionPlan
    let currency: CurrencyCode
    let telemetry: LocalCLITelemetry?
    let isSyncing: Bool
    let onSyncApi: () -> Void
    let onTogglePin: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                ZStack {
                    Circle()
                        .fill(Color(hex: "#161B26"))
                        .frame(width: 26, height: 26)
                    ProviderGlyph(provider: plan.provider, size: 15)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(plan.name)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text("\(plan.quotaWindowLabel) · \(plan.nextBillingDate)")
                        .font(.system(size: 11))
                        .foregroundStyle(Color(hex: "#A3ADC2"))
                }

                Spacer(minLength: 8)

                if plan.provider.supportsLiveSync {
                    Button(action: onSyncApi) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(Color.white.opacity(0.10)))
                    }
                    .buttonStyle(.plain)
                    .disabled(isSyncing)
                    .help("Синхронизировать баланс")
                }

                Button(action: onTogglePin) {
                    Text(plan.isPinned ? "Закреплено" : "Закрепить")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(plan.isPinned ? Color(hex: "#34D399") : Color(hex: "#CBD5E1"))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule().fill(Color.white.opacity(plan.isPinned ? 0.14 : 0.08))
                        )
                }
                .buttonStyle(.plain)

                Button(action: onOpenSettings) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .help("Открыть настройки")
            }

            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(currency.format(usdAmount: plan.spentUsd))
                        .font(.system(size: 17, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white)
                    Text("Потрачено")
                        .font(.system(size: 11))
                        .foregroundStyle(Color(hex: "#A3ADC2"))
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(currency.format(usdAmount: plan.remainingUsd))
                        .font(.system(size: 17, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white)
                    Text("Остаток")
                        .font(.system(size: 11))
                        .foregroundStyle(Color(hex: "#A3ADC2"))
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(plan.clampedPercent)%")
                        .font(.system(size: 17, weight: .bold).monospacedDigit())
                        .foregroundStyle(Color(hex: plan.colorHex))
                    Text("Лимит: \(currency.format(usdAmount: plan.budgetUsd))")
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(Color(hex: "#A3ADC2"))
                }
            }

            if let tel = telemetry, (tel.claudeSessionsFound > 0 || tel.codexSessionsFound > 0) {
                Text("Локальные CLI: \(tel.claudeSessionsFound) Claude / \(tel.codexSessionsFound) Codex · \(tel.totalTokens.formatted()) ток.")
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(Color(hex: "#A3ADC2"))
                    .padding(.top, 2)
            }
        }
        .padding(14)
        .frame(width: 344, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(hex: "#0D1017").opacity(0.96))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.16), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.40), radius: 18, x: 0, y: 8)
    }
}
