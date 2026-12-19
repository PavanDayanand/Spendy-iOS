//
//  UncategorizedStackSection.swift
//  Spendy
//
//  Compact monochrome review stack with smooth card-by-card unfolding depth.
//  Tapping any item opens Spendy's existing TransactionDetailSheet.
//

import SwiftUI

struct UncategorizedStackSection: View {
    @Environment(ExpenseStore.self) private var store
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let transactions: [Transaction]
    var amountsHidden: Bool = false
    @Binding var isExpanded: Bool
    var onExpandContainer: (() -> Void)? = nil
    var onInspect: (Transaction) -> Void

    private let stackStepY: CGFloat = 7
    private let stackScaleStep: CGFloat = 0.042
    private let rowHeight: CGFloat = 60

    private var visiblePeekCount: Int {
        min(max(0, transactions.count - 1), 2)
    }

    private var collapsedPeekHeight: CGFloat {
        CGFloat(visiblePeekCount) * stackStepY
    }

    private var totalAmount: Double {
        transactions.reduce(0.0) { $0 + $1.amount }
    }

    private var isNetOutflow: Bool {
        let net = transactions.reduce(0.0) { sum, tx in
            switch tx.type {
            case .expense: return sum - tx.amount
            case .income: return sum + tx.amount
            case .transfer: return sum
            }
        }
        return net <= 0
    }

    private var reviewHeadline: String {
        transactions.count == 1
            ? "1 needs review"
            : "\(transactions.count) need review"
    }

    var body: some View {
        if !transactions.isEmpty {
            Group {
                if transactions.count == 1, let single = transactions.first {
                    singleRowCard(single)
                } else {
                    stackContainer
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.40, dampingFraction: 0.84), value: isExpanded)
            .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.86), value: transactions.map(\.id))
            .accessibilityIdentifier("uncategorized-stack-section")
        }
    }

    // MARK: - Single Uncategorized Item (1 compact row -> TransactionDetailSheet)
    private func singleRowCard(_ tx: Transaction) -> some View {
        reviewRowButton(tx, showsNeedsCategoryHint: true)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(deckSurface(depth: 0))
    }

    // MARK: - Multi-Item Continuous Unfolding Deck (No abrupt view swap)
    private var stackContainer: some View {
        VStack(spacing: 0) {
            // Persistent front header card — never unmounts or jumps.
            Button {
                toggleExpanded()
            } label: {
                summaryHeaderContent
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                    .background(deckSurface(depth: 0))
                    .contentShape(Rectangle())
            }
            .buttonStyle(ReviewCardPressStyle())
            .zIndex(100)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(reviewHeadline), \(amountsHidden ? "amount hidden" : formattedTotal)")
            .accessibilityHint(isExpanded ? "Collapses review stack" : "Expands to review each transaction")
            .accessibilityIdentifier("uncategorized-stack-collapsed")

            // Continuous stack area: smoothly unfurls from peeking edges into full rows.
            ZStack(alignment: .top) {
                ForEach(Array(transactions.enumerated()), id: \.element.id) { index, tx in
                    let isPeekCard = index < 2
                    let collapsedY = CGFloat(min(index, 1)) * stackStepY - rowHeight + stackStepY
                    let expandedY = CGFloat(index) * (rowHeight + 6) + 8
                    let collapsedScale = max(0.88, 1.0 - CGFloat(index + 1) * stackScaleStep)
                    let collapsedOpacity: Double = isPeekCard ? (index == 0 ? 0.90 : 0.72) : 0.0

                    reviewRowButton(tx, showsNeedsCategoryHint: false)
                        .padding(.horizontal, 12)
                        .frame(maxWidth: .infinity)
                        .frame(height: rowHeight)
                        .background(deckSurface(depth: isExpanded ? 0 : min(index + 1, 2)))
                        .opacity(isExpanded ? 1.0 : collapsedOpacity)
                        .scaleEffect(isExpanded ? 1.0 : collapsedScale, anchor: .bottom)
                        .offset(y: isExpanded ? expandedY : collapsedY)
                        .zIndex(Double(transactions.count - index))
                        .allowsHitTesting(isExpanded)
                        .accessibilityHidden(!isExpanded)
                        .animation(
                            reduceMotion
                                ? nil
                                : .spring(response: 0.42, dampingFraction: 0.84)
                                    .delay(isExpanded ? Double(min(index, 5)) * 0.028 : Double(max(0, 3 - index)) * 0.015),
                            value: isExpanded
                        )
                }
            }
            .frame(
                height: isExpanded
                    ? CGFloat(transactions.count) * (rowHeight + 6) + 8
                    : collapsedPeekHeight,
                alignment: .top
            )
            .zIndex(1)
        }
    }

    private var summaryHeaderContent: some View {
        HStack(spacing: 12) {
            questionBadge(prominent: true)

            VStack(alignment: .leading, spacing: 2) {
                Text(reviewHeadline)
                    .font(AppTypography.rowTitle)
                    .foregroundStyle(SpendyColors.textPrimary)
                    .lineLimit(1)

                HStack(spacing: 4) {
                    Image(systemName: isNetOutflow ? "arrow.up.right.circle.fill" : "arrow.down.left.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(SpendyColors.textSecondary)
                        .accessibilityHidden(true)

                    Text(amountsHidden ? "••••" : formattedTotal)
                        .font(.footnote.weight(.medium))
                        .fontDesign(.rounded)
                        .monospacedDigit()
                        .foregroundStyle(SpendyColors.textSecondary)
                }
            }

            Spacer(minLength: 8)

            Image(systemName: "chevron.down")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(SpendyColors.textTertiary)
                .rotationEffect(.degrees(isExpanded ? 180 : 0))
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
        }
    }

    // MARK: - Review Row -> Opens existing TransactionDetailSheet
    private func reviewRowButton(_ tx: Transaction, showsNeedsCategoryHint: Bool) -> some View {
        let title = displayReviewTitle(for: tx)
        let account = store.account(for: tx.accountId)
        let subtitle = showsNeedsCategoryHint
            ? "Needs category · \(account.label)"
            : account.label

        return Button {
            HapticsManager.shared.trigger(.light)
            onInspect(tx)
        } label: {
            HStack(spacing: 12) {
                questionBadge(prominent: false)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(AppTypography.rowTitle)
                        .foregroundStyle(SpendyColors.textPrimary)
                        .lineLimit(1)

                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(SpendyColors.textSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(amountsHidden ? "••••" : signedAmountText(for: tx))
                        .spendyRowAmount()
                        .foregroundStyle(tx.type == .income ? SpendyColors.incomeGreen : SpendyColors.textPrimary)

                    HStack(spacing: 3) {
                        Text(tx.date.formattedRelative)
                            .font(.caption)
                            .foregroundStyle(SpendyColors.textSecondary)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(SpendyColors.textTertiary)
                    }
                }
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(amountsHidden ? "amount hidden" : signedAmountText(for: tx)), \(subtitle)")
        .accessibilityHint("Opens transaction details to review and categorize")
        .accessibilityIdentifier("uncategorized-review-\(tx.id)")
    }

    private func questionBadge(prominent: Bool) -> some View {
        ZStack {
            Circle()
                .fill(questionBadgeFill(prominent: prominent))
                .frame(width: 40, height: 40)
                .overlay {
                    Circle()
                        .stroke(
                            colorScheme == .dark
                                ? Color.white.opacity(prominent ? 0.14 : 0.08)
                                : Color.black.opacity(prominent ? 0.09 : 0.05),
                            lineWidth: 0.7
                        )
                }
            Image(systemName: "questionmark")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(prominent ? SpendyColors.textPrimary : SpendyColors.textSecondary)
        }
        .frame(width: 44, height: 44)
        .accessibilityHidden(true)
    }

    // MARK: - Helpers & Layered Surfaces
    private func displayReviewTitle(for tx: Transaction) -> String {
        let trimmed = tx.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "Receipt" {
            return "Uncategorized"
        }
        return trimmed
    }

    private var formattedTotal: String {
        totalAmount.formattedCurrency(symbol: store.currencySymbol, decimals: 2)
    }

    private func signedAmountText(for tx: Transaction) -> String {
        let formatted = tx.amount.formattedCurrency(symbol: store.currencySymbol, decimals: 2)
        switch tx.type {
        case .expense: return "-" + formatted
        case .income: return "+" + formatted
        case .transfer: return formatted
        }
    }

    private func toggleExpanded() {
        HapticsManager.shared.trigger(.selection)
        let willExpand = !isExpanded
        if willExpand {
            onExpandContainer?()
        }
        withAnimation(reduceMotion ? nil : .spring(response: 0.40, dampingFraction: 0.84)) {
            isExpanded = willExpand
        }
    }

    private func questionBadgeFill(prominent: Bool) -> Color {
        if colorScheme == .dark {
            return prominent ? Color.white.opacity(0.14) : Color.white.opacity(0.09)
        }
        return prominent ? Color.black.opacity(0.08) : Color.black.opacity(0.05)
    }

    private func deckSurface(depth: Int) -> some View {
        let fill: Color
        if colorScheme == .dark {
            switch depth {
            case 0: fill = Color(white: 44.0 / 255.0)
            case 1: fill = Color(white: 36.0 / 255.0)
            default: fill = Color(white: 29.0 / 255.0)
            }
        } else {
            switch depth {
            case 0: fill = Color.white
            case 1: fill = Color(white: 247.0 / 255.0)
            default: fill = Color(white: 239.0 / 255.0)
            }
        }

        let topRimOpacity = colorScheme == .dark
            ? (depth == 0 ? 0.17 : (depth == 1 ? 0.10 : 0.06))
            : (depth == 0 ? 0.07 : 0.05)
        let bottomRimOpacity = colorScheme == .dark ? 0.04 : 0.09
        let shadowOpacity = colorScheme == .dark
            ? (depth == 0 ? 0.34 : (depth == 1 ? 0.22 : 0.14))
            : (depth == 0 ? 0.08 : (depth == 1 ? 0.05 : 0.03))

        return RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(fill)
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [
                                (colorScheme == .dark ? Color.white : Color.black).opacity(topRimOpacity),
                                (colorScheme == .dark ? Color.white : Color.black).opacity(bottomRimOpacity)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
            }
            .shadow(
                color: Color.black.opacity(shadowOpacity),
                radius: depth == 0 ? 8 : 4,
                x: 0,
                y: depth == 0 ? 3 : 2
            )
    }
}

private struct ReviewCardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: configuration.isPressed)
    }
}
