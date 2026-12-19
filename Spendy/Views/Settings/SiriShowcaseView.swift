//
//  SiriShowcaseView.swift
//  Spendy
//
//  Minimal monochrome Liquid Glass showcase for Siri & Shortcuts in Settings.
//

import AppIntents
import SwiftUI
import UIKit

struct SiriShowcaseView: View {
    enum Scenario: String, CaseIterable, Identifiable {
        case log = "Log"
        case spending = "Spent"
        case budget = "Budget"
        case bills = "Bills"

        var id: Self { self }

        var symbol: String {
            switch self {
            case .log: "plus"
            case .spending: "chart.bar"
            case .budget: "target"
            case .bills: "arrow.triangle.2.circlepath"
            }
        }
    }

    private struct VoiceExample: Identifiable {
        let id: String
        let scenario: Scenario
        let symbol: String
        let phrase: String
    }

    @Environment(ExpenseStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedScenario: Scenario = .log
    @State private var copiedId: String? = nil
    @State private var showSiriTip: Bool = true

    private var currencySymbol: String { store.currencySymbol }

    private var examples: [VoiceExample] {
        let coffee = SpendyIntentLogic.formatAmount(240, symbol: currencySymbol)
        return [
            VoiceExample(
                id: "log",
                scenario: .log,
                symbol: "cup.and.saucer",
                phrase: "Spent \(coffee) on coffee in Spendy"
            ),
            VoiceExample(
                id: "spending",
                scenario: .spending,
                symbol: "chart.bar",
                phrase: "How much did I spend this month?"
            ),
            VoiceExample(
                id: "budget",
                scenario: .budget,
                symbol: "target",
                phrase: "How much budget is left?"
            ),
            VoiceExample(
                id: "bills",
                scenario: .bills,
                symbol: "arrow.triangle.2.circlepath",
                phrase: "Check upcoming bills in Spendy"
            )
        ]
    }

    var body: some View {
        ZStack {
            SpendyColors.settingsBackground
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                SpendyGlassEffectContainer(spacing: AppSpacing.lg20) {
                    VStack(alignment: .leading, spacing: AppSpacing.lg) {
                        header
                        siriGlassShowcase
                        voiceExamplesCard
                        systemActions
                    }
                    .padding(.horizontal, AppSpacing.lg20)
                    .padding(.top, AppSpacing.sm)
                    .padding(.bottom, AppSpacing.xxl)
                    .frame(maxWidth: 680)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .navigationTitle("Siri")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: selectedScenario)
        .sensoryFeedback(.success, trigger: copiedId)
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Talk to Spendy.")
                .font(.title2.bold())
                .foregroundStyle(SpendyColors.textPrimary)

            Text("Speak naturally to log expenses, check spending, or inspect upcoming bills.")
                .font(.subheadline)
                .foregroundStyle(SpendyColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Monochrome Liquid Glass Siri Card

    private var siriGlassShowcase: some View {
        VStack(spacing: AppSpacing.md) {
            GlassSegmentedPicker(
                selection: $selectedScenario,
                items: Scenario.allCases,
                titleFor: \.rawValue,
                iconFor: \.symbol
            )
            .accessibilityLabel("Siri card preview")

            VStack(alignment: .leading, spacing: AppSpacing.md14) {
                HStack(spacing: AppSpacing.md10) {
                    monochromeVoiceMark

                    Text("“\(activePhrase)”")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SpendyColors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 8)

                    Text("Siri")
                        .font(AppTypography.captionMedium)
                        .foregroundStyle(SpendyColors.textSecondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(SpendyColors.chipBackground, in: Capsule())
                }

                snippetCard
                    .frame(maxWidth: .infinity)
                    .background {
                        RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                            .fill(SpendyColors.cardBackgroundSecondary.opacity(colorScheme == .dark ? 0.55 : 0.72))
                            .overlay {
                                RoundedRectangle(cornerRadius: AppRadius.card, style: .continuous)
                                    .stroke(SpendyColors.separator, lineWidth: 0.75)
                            }
                    }
                    .id(selectedScenario)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .asymmetric(
                                insertion: .scale(scale: 0.97).combined(with: .opacity),
                                removal: .opacity
                            )
                    )
            }
            .padding(AppSpacing.lg18)
            .nativeLiquidGlass(cornerRadius: AppRadius.drawer, isInteractive: true)
            .overlay {
                RoundedRectangle(cornerRadius: AppRadius.drawer, style: .continuous)
                    .strokeBorder(monochromeSpecularRim, lineWidth: 0.9)
                    .allowsHitTesting(false)
            }
            .spendyCardLift()
            .animation(reduceMotion ? .easeInOut(duration: 0.16) : AppMotion.fluidSpring, value: selectedScenario)
        }
    }

    private var monochromeSpecularRim: LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(colorScheme == .dark ? 0.20 : 0.85),
                SpendyColors.separator
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var monochromeVoiceMark: some View {
        ZStack {
            Circle()
                .fill(SpendyColors.elevatedControlFill)
                .frame(width: 28, height: 28)

            Image(systemName: "waveform")
                .font(.caption.weight(.bold))
                .foregroundStyle(SpendyColors.elevatedControlForeground)
        }
        .accessibilityHidden(true)
    }

    private var activePhrase: String {
        examples.first(where: { $0.scenario == selectedScenario })?.phrase
            ?? examples[0].phrase
    }

    @ViewBuilder
    private var snippetCard: some View {
        switch selectedScenario {
        case .log:
            TransactionSnippetView(
                amountText: SpendyIntentLogic.formatAmount(240, symbol: currencySymbol),
                title: "Coffee",
                symbol: SFIcons.coffee,
                subtitle: "Expense logged · Cash"
            )
        case .spending:
            if store.transactions.isEmpty {
                SpendingSummarySnippetView(
                    title: "Spending · This month",
                    totalText: SpendyIntentLogic.formatAmount(5670, symbol: currencySymbol),
                    subtitle: "12 transactions",
                    symbol: "chart.bar",
                    breakdown: [
                        SnippetCategoryBreakdownItem(
                            id: "food",
                            name: "Food & Dining",
                            symbol: SFIcons.food,
                            amountText: SpendyIntentLogic.formatAmount(2450, symbol: currencySymbol),
                            share: 0.43
                        ),
                        SnippetCategoryBreakdownItem(
                            id: "groceries",
                            name: "Groceries",
                            symbol: SFIcons.groceries,
                            amountText: SpendyIntentLogic.formatAmount(1890, symbol: currencySymbol),
                            share: 0.33
                        ),
                        SnippetCategoryBreakdownItem(
                            id: "coffee",
                            name: "Coffee",
                            symbol: SFIcons.coffee,
                            amountText: SpendyIntentLogic.formatAmount(1330, symbol: currencySymbol),
                            share: 0.24
                        )
                    ]
                )
            } else {
                SpendyIntentLogic.spendingSummary(period: .month).view
            }
        case .budget:
            if store.budget.isActive && store.budgetTargetAmount(for: store.budget.period) > 0 {
                SpendyIntentLogic.budgetStatus().view
            } else {
                BudgetStatusSnippetView(
                    headlineAmount: SpendyIntentLogic.formatAmount(8330, symbol: currencySymbol),
                    statusTitle: "Remaining budget",
                    caption: "\(SpendyIntentLogic.formatAmount(595, symbol: currencySymbol)) per day left · 14 days left",
                    progress: 0.41,
                    isOverBudget: false,
                    hasBudget: true
                )
            }
        case .bills:
            let active = store.subscriptions.filter { !$0.isCancelled && !$0.isPaused }
            if active.isEmpty {
                SubscriptionsSnippetView(
                    title: "Subscriptions",
                    monthlyTotalText: "\(SpendyIntentLogic.formatAmount(1198, symbol: currencySymbol))/mo",
                    subtitle: "3 active · Next: Music due tomorrow",
                    items: [
                        SnippetSubscriptionRowItem(
                            id: "music",
                            name: "Apple Music",
                            symbol: SFIcons.music,
                            amountText: SpendyIntentLogic.formatAmount(119, symbol: currencySymbol),
                            dueText: "due tomorrow"
                        ),
                        SnippetSubscriptionRowItem(
                            id: "icloud",
                            name: "iCloud+",
                            symbol: SFIcons.cloudStorage,
                            amountText: SpendyIntentLogic.formatAmount(219, symbol: currencySymbol),
                            dueText: "in 4 days"
                        )
                    ]
                )
            } else {
                SpendyIntentLogic.subscriptionsSummary().view
            }
        }
    }

    // MARK: - Try Saying (Liquid Glass)

    private var voiceExamplesCard: some View {
        VStack(alignment: .leading, spacing: AppSpacing.sm) {
            Text("Try saying")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(SpendyColors.textSecondary)
                .padding(.horizontal, 4)

            VStack(spacing: 0) {
                ForEach(Array(examples.enumerated()), id: \.element.id) { index, item in
                    Button {
                        withAnimation(reduceMotion ? .easeInOut(duration: 0.16) : AppMotion.fluidSpring) {
                            selectedScenario = item.scenario
                        }
                        copyPhrase(id: item.id, text: item.phrase)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: item.symbol)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(SpendyColors.textPrimary)
                                .frame(width: 28, height: 28)
                                .accessibilityHidden(true)

                            Text("“\(item.phrase)”")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(SpendyColors.textPrimary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)

                            Spacer(minLength: 8)

                            Image(systemName: copiedId == item.id ? "checkmark" : "doc.on.doc")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(copiedId == item.id ? SpendyColors.textPrimary : SpendyColors.textTertiary)
                                .contentTransition(.symbolEffect(.replace))
                                .accessibilityHidden(true)
                        }
                        .padding(.horizontal, AppSpacing.md)
                        .padding(.vertical, 10)
                        .frame(minHeight: 48, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.phrase)
                    .accessibilityHint("Previews the Siri card and copies the phrase.")

                    if index < examples.count - 1 {
                        Divider()
                            .overlay(SpendyColors.separator)
                            .padding(.leading, 56)
                    }
                }
            }
            .nativeLiquidGlass(cornerRadius: AppRadius.large, isInteractive: false)
        }
    }

    // MARK: - Native Siri Tip & Shortcuts Link

    private var systemActions: some View {
        VStack(alignment: .leading, spacing: AppSpacing.md12) {
            if showSiriTip {
                SiriTipView(intent: LogTransactionIntent(type: .expense), isVisible: $showSiriTip)
                    .siriTipViewStyle(.automatic)
            }

            HStack {
                ShortcutsLink()
                    .shortcutsLinkStyle(.automatic)
                    .frame(minHeight: 44)
                Spacer()
            }
        }
    }

    private func copyPhrase(id: String, text: String) {
        UIPasteboard.general.string = text
        copiedId = id
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            if copiedId == id {
                copiedId = nil
            }
        }
    }
}
