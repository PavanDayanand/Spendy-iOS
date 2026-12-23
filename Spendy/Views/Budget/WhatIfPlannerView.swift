//
//  WhatIfPlannerView.swift
//  Spendy
//
//  Interactive Budget Calculator / What-If Planner with Apple Design Surface
//

import SwiftUI

struct WhatIfPlannerView: View {
    @Environment(ExpenseStore.self) private var store
    @State private var customDailySpend: Double = 500.0
    
    private var sliderMax: Double {
        let target = store.budgetTargetAmount(for: store.budget.period)
        let days = max(1, store.budgetDaysLeft)
        return max(2000.0, (target / Double(days)) * 2.5)
    }
    
    var body: some View {
        VStack(spacing: 16) {
            // Header
            HStack {
                Text("Daily spend")
                    .font(AppTypography.subheadlineSemibold)
                    .foregroundStyle(SpendyColors.textSecondary)
                Spacer()
                Text(customDailySpend.formattedCurrency(symbol: store.currencySymbol, decimals: 0))
                    .spendyNumberFont(size: 30, weight: .bold, tracking: -0.5)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(SpendyColors.textPrimary)
            }
            
            // Custom Tick Slider with Snapping & Tick-crossing Haptics
            CustomSpendSlider(
                value: $customDailySpend,
                maxRange: sliderMax,
                currencySymbol: store.currencySymbol
            )
            
            Divider().overlay(SpendyColors.separator)
            
            // Stats Row
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Projected expenses")
                        .font(AppTypography.captionMedium)
                        .foregroundStyle(SpendyColors.textTertiary)
                    
                    let projectedExp = store.customProjectedExpenses(dailySpend: customDailySpend)
                    Text(projectedExp.formattedCurrency(symbol: store.currencySymbol, decimals: 0))
                        .spendyNumberFont(size: 17, weight: .bold, tracking: -0.5)
                        .foregroundStyle(SpendyColors.textPrimary)
                }
                
                Spacer()
                
                VStack(alignment: .trailing, spacing: 4) {
                    Text("Cycle-end balance")
                        .font(AppTypography.captionMedium)
                        .foregroundStyle(SpendyColors.textTertiary)
                    
                    let endBalance = store.customProjectedEndBalance(dailySpend: customDailySpend)
                    Text(endBalance.formattedCurrency(symbol: store.currencySymbol, decimals: 0))
                        .spendyNumberFont(size: 17, weight: .bold, tracking: -0.5)
                        .foregroundStyle(endBalance < 0 ? SpendyColors.expenseRed : SpendyColors.incomeGreen)
                }
            }
        }
        .padding(.horizontal, 4)
        .onAppear {
            let initial = store.safeDailyAllowance > 0 ? store.safeDailyAllowance : 500.0
            customDailySpend = (initial / 50).rounded() * 50
        }
    }
}

// MARK: - Custom Spend Slider Component
private struct CustomSpendSlider: View {
    @Binding var value: Double
    let maxRange: Double
    let currencySymbol: String
    
    private let totalTicks = 9
    
    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let thumbSize: CGFloat = 44
            let travel = max(1, width - thumbSize)
            let fraction = min(1, max(0, maxRange > 0 ? value / maxRange : 0))
            let thumbX = CGFloat(fraction) * travel

            VStack(alignment: .leading, spacing: 10) {
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(SpendyColors.cardBackgroundSecondary)
                    Capsule()
                        .fill(SpendyColors.textPrimary.opacity(0.08))
                        .frame(width: thumbX + thumbSize)

                    HStack {
                        ForEach(0..<totalTicks, id: \.self) { index in
                            Capsule()
                                .fill(SpendyColors.textSecondary.opacity(0.45))
                                .frame(width: 2, height: index.isMultiple(of: 2) ? 14 : 8)
                            if index < totalTicks - 1 { Spacer(minLength: 0) }
                        }
                    }
                    .padding(.horizontal, thumbSize / 2)
                    .accessibilityHidden(true)

                    Circle()
                        .fill(SpendyColors.elevatedControlFill)
                        .overlay {
                            HStack(spacing: 3) {
                                Capsule().frame(width: 2, height: 12)
                                Capsule().frame(width: 2, height: 12)
                            }
                            .foregroundStyle(SpendyColors.elevatedControlForeground.opacity(0.55))
                        }
                        .frame(width: thumbSize, height: thumbSize)
                        .offset(x: thumbX)
                }
                .frame(height: 56)
                .contentShape(Capsule())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            let rawFraction = min(1, max(0, (gesture.location.x - thumbSize / 2) / travel))
                            let rawValue = rawFraction * maxRange
                            let snappedValue = (rawValue / 50).rounded() * 50
                            let finalValue = min(maxRange, max(0, snappedValue))
                            if finalValue != value {
                                let oldNotch = Int(round((value / maxRange) * Double(totalTicks - 1)))
                                let newNotch = Int(round((finalValue / maxRange) * Double(totalTicks - 1)))
                                if oldNotch != newNotch {
                                    HapticsManager.shared.trigger(.selection)
                                }
                                value = finalValue
                            }
                        }
                )

                // Labels below ticks
                HStack {
                    Text(0.0.formattedCurrency(symbol: currencySymbol, decimals: 0))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(SpendyColors.textTertiary)
                    
                    Spacer()
                    
                    let midValue = maxRange / 2
                    Text(midValue.formattedCurrency(symbol: currencySymbol, decimals: 0))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(SpendyColors.textTertiary)
                    
                    Spacer()
                    
                    Text(maxRange.formattedCurrency(symbol: currencySymbol, decimals: 0))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(SpendyColors.textTertiary)
                }
                .padding(.top, 4)
            }
        }
        .frame(height: 88)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Daily spend limit")
        .accessibilityValue("\(Int(value)) \(currencySymbol)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                value = min(maxRange, value + 50)
                HapticsManager.shared.trigger(.selection)
            case .decrement:
                value = max(0, value - 50)
                HapticsManager.shared.trigger(.selection)
            @unknown default:
                break
            }
        }
    }
}
