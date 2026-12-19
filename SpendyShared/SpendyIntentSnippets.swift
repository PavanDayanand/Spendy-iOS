//
//  SpendyIntentSnippets.swift
//  Spendy
//
//  Monochrome SwiftUI snippet cards rendered inside Siri and Shortcuts.
//

import SwiftUI

struct SpendySnippetIconBadge: View {
    let symbol: String
    let fallbackText: String
    var size: CGFloat = 42

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(.primary)
                .frame(width: size, height: size)
            Group {
                if symbol == "Aa" || symbol.isEmpty {
                    Text(String(fallbackText.prefix(1)).uppercased())
                        .font(.system(size: size * 0.44, weight: .bold, design: .rounded))
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: size * 0.44, weight: .semibold))
                        .symbolRenderingMode(.monochrome)
                }
            }
            .foregroundStyle(.background)
        }
        .accessibilityHidden(true)
    }
}

struct TransactionSnippetView: View {
    let amountText: String
    let title: String
    let symbol: String
    let subtitle: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            SpendySnippetIconBadge(symbol: symbol, fallbackText: title, size: 44)

            VStack(alignment: .leading, spacing: 3) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(title)
                            .font(.headline)
                            .fixedSize()
                        Spacer(minLength: 0)
                        amountLabel
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .font(.headline)
                            .fixedSize(horizontal: false, vertical: true)
                        amountLabel
                    }
                }
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: 72, alignment: .center)
    }

    private var amountLabel: some View {
        Text(amountText)
            .font(.title3.weight(.semibold).monospacedDigit())
            .fontDesign(.rounded)
            .fixedSize(horizontal: true, vertical: false)
    }
}

struct SnippetCategoryBreakdownItem: Identifiable, Sendable {
    let id: String
    let name: String
    let symbol: String
    let amountText: String
    let share: Double
}

struct SpendingSummarySnippetView: View {
    let title: String
    let totalText: String
    let subtitle: String
    let symbol: String
    let breakdown: [SnippetCategoryBreakdownItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                SpendySnippetIconBadge(symbol: symbol, fallbackText: title, size: 40)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(totalText)
                        .font(.title2.weight(.bold).monospacedDigit())
                        .fontDesign(.rounded)
                }

                Spacer(minLength: 0)
            }

            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !breakdown.isEmpty {
                Divider()
                VStack(spacing: 8) {
                    ForEach(breakdown.prefix(3)) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Image(systemName: item.symbol)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 16)
                                Text(item.name)
                                    .font(.subheadline.weight(.medium))
                                    .lineLimit(1)
                                Spacer(minLength: 8)
                                Text(item.amountText)
                                    .font(.subheadline.weight(.semibold).monospacedDigit())
                                    .fontDesign(.rounded)
                            }
                            ProgressView(value: min(1, max(0, item.share)))
                                .progressViewStyle(.linear)
                                .tint(.primary)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct BudgetStatusSnippetView: View {
    let headlineAmount: String
    let statusTitle: String
    let caption: String
    let progress: Double
    let isOverBudget: Bool
    let hasBudget: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                SpendySnippetIconBadge(
                    symbol: hasBudget ? (isOverBudget ? "exclamationmark.circle" : "target") : "circle.dotted",
                    fallbackText: "B",
                    size: 40
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(statusTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(headlineAmount)
                        .font(.title2.weight(.bold).monospacedDigit())
                        .fontDesign(.rounded)
                }

                Spacer(minLength: 0)
            }

            if hasBudget {
                ProgressView(value: min(1, max(0, progress)))
                    .progressViewStyle(.linear)
                    .tint(.primary)
            }

            Text(caption)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SnippetSubscriptionRowItem: Identifiable, Sendable {
    let id: String
    let name: String
    let symbol: String
    let amountText: String
    let dueText: String
}

struct SubscriptionsSnippetView: View {
    let title: String
    let monthlyTotalText: String
    let subtitle: String
    let items: [SnippetSubscriptionRowItem]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                SpendySnippetIconBadge(symbol: "arrow.triangle.2.circlepath", fallbackText: "S", size: 40)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(monthlyTotalText)
                        .font(.title2.weight(.bold).monospacedDigit())
                        .fontDesign(.rounded)
                }
                Spacer(minLength: 0)
            }

            Text(subtitle)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if !items.isEmpty {
                Divider()
                VStack(spacing: 8) {
                    ForEach(items.prefix(3)) { item in
                        HStack(spacing: 10) {
                            Image(systemName: item.symbol)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 20)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.name)
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(1)
                                Text(item.dueText)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 8)
                            Text(item.amountText)
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .fontDesign(.rounded)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct EntityCardSnippetView: View {
    let title: String
    let subtitle: String
    let symbol: String
    let primaryMetric: String?
    let compact: Bool

    var body: some View {
        HStack(spacing: 12) {
            SpendySnippetIconBadge(symbol: symbol, fallbackText: title, size: compact ? 36 : 42)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(compact ? .subheadline.weight(.semibold) : .headline)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if let primaryMetric, !primaryMetric.isEmpty {
                Text(primaryMetric)
                    .font((compact ? Font.subheadline : Font.title3).weight(.semibold).monospacedDigit())
                    .fontDesign(.rounded)
            }
        }
        .padding(.horizontal, compact ? 12 : 16)
        .padding(.vertical, compact ? 10 : 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
