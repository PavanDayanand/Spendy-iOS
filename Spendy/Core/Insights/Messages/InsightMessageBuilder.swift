//
//  InsightMessageBuilder.swift
//  Spendy
//
//  Deterministic, human-authored insight copy. You-voice, named entities,
//  no lecture words. Zero generative models.
//

import Foundation

struct InsightMessagePayload: Sendable {
    let headline: String
    let supportingText: String?
    let emphasis: [InsightEmphasis]
    let actionTitle: String?
}

enum InsightMessageBuilder {
    
    static func buildMessage(
        for candidate: InsightCandidate,
        currencySymbol: String
    ) -> InsightMessagePayload {
        let hasDestination = candidate.destination != nil
        
        switch candidate.evidence {
        case .averageExpense(let average, let count):
            let amount = formatCurrency(average, symbol: currencySymbol)
            return InsightMessagePayload(headline: "Your average recorded expense is \(amount).",
                supportingText: "Based on \(count) expenses in the selected period.", emphasis: [.highlight(amount)], actionTitle: nil)
        case .largestExpense(_, let title, let amount, let share):
            let formatted = formatCurrency(amount, symbol: currencySymbol)
            return InsightMessagePayload(headline: "\(title) is your largest recorded expense.",
                supportingText: "\(formatted), or \(Int(share.rounded()))% of this period's spending.",
                emphasis: [.highlight(formatted)], actionTitle: hasDestination ? "View Transaction →" : nil)
        case .spendingDays(let days, let total):
            let amount = formatCurrency(total / Double(max(1, days)), symbol: currencySymbol)
            return InsightMessagePayload(headline: "Expenses logged on \(daysWord(days)) this period.",
                supportingText: "An average of \(amount) per active spending day.", emphasis: [.highlight(amount)], actionTitle: nil)
        case .recordedSpending(let total, let count, let period):
            let amount = formatCurrency(total, symbol: currencySymbol)
            return InsightMessagePayload(headline: "\(amount) logged \(period.currentPeriodPhrase).",
                supportingText: "\(count) recorded expenses. Transfers aren't counted.",
                emphasis: [.highlight(amount)], actionTitle: nil)

            
        case .spendingVelocity(_, let baseline, let deltaPercent, let projected, _, let period):
            let formattedProjected = formatCurrency(projected, symbol: currencySymbol)
            let formattedBaseline = formatCurrency(baseline, symbol: currencySymbol)
            let formattedPct = "\(Int(abs(deltaPercent)))%"
            let direction = deltaPercent > 0 ? "more" : "less"
            return InsightMessagePayload(
                headline: "You're on pace to spend \(formattedPct) \(direction).",
                supportingText: "About \(formattedProjected) \(period.currentPeriodPhrase) at this pace, versus \(formattedBaseline) \(period.baselinePeriodPhrase).",
                emphasis: [.highlight(formattedPct), .highlight(formattedProjected)],
                actionTitle: hasDestination ? (candidate.actionTitle ?? "View spending →") : nil
            )
            
        case .budgetExceeded(let limit, let spent, let excess):
            let formattedExcess = formatCurrency(excess, symbol: currencySymbol)
            let formattedSpent = formatCurrency(spent, symbol: currencySymbol)
            let formattedLimit = formatCurrency(limit, symbol: currencySymbol)
            return InsightMessagePayload(
                headline: "You're \(formattedExcess) over budget.",
                supportingText: "\(formattedSpent) recorded against a \(formattedLimit) limit this cycle.",
                emphasis: [.highlight(formattedExcess), .highlight(formattedSpent)],
                actionTitle: hasDestination ? (candidate.actionTitle ?? "View Budget →") : nil
            )
            
        case .budgetPacing(_, _, let pctSpent, let overPace, _, let exhaustionDate, let safeDaily, let daysRemaining):
            let formattedSafeDaily = formatCurrency(safeDaily, symbol: currencySymbol)
            let formattedPct = "\(Int(pctSpent))%"
            let daysText = daysWord(daysRemaining)
            
            if let date = exhaustionDate {
                let dateStr = formatDateShort(date)
                return InsightMessagePayload(
                    headline: "Your budget may run out by \(dateStr).",
                    supportingText: "Estimate uses your current pace; \(formattedSafeDaily) a day remains for \(daysText).",
                    emphasis: [.highlight(dateStr), .highlight(formattedSafeDaily), .date(date)],
                    actionTitle: hasDestination ? (candidate.actionTitle ?? "View Budget →") : nil
                )
            } else if overPace > 12.0 {
                return InsightMessagePayload(
                    headline: "Your budget is being used ahead of pace.",
                    supportingText: "\(formattedPct) used, with \(daysText) left.",
                    emphasis: [.highlight(formattedPct), .count(daysRemaining)],
                    actionTitle: hasDestination ? (candidate.actionTitle ?? "View Budget →") : nil
                )
            } else if safeDaily > 0 {
                return InsightMessagePayload(
                    headline: "\(formattedSafeDaily) a day remains in your budget.",
                    supportingText: "\(formattedPct) used, with \(daysText) left this cycle.",
                    emphasis: [.highlight(formattedSafeDaily), .count(daysRemaining)],
                    actionTitle: hasDestination ? (candidate.actionTitle ?? "View Budget →") : nil
                )
            } else {
                return InsightMessagePayload(
                    headline: "Your budget has \(daysText) left.",
                    supportingText: "\(formattedPct) used so far.",
                    emphasis: [.highlight(formattedPct)],
                    actionTitle: hasDestination ? (candidate.actionTitle ?? "View Budget →") : nil
                )
            }
            
        case .categoryTrend(_, let name, _, _, let deltaAmount, let deltaPercent, let period):
            let formattedAmount = formatCurrency(abs(deltaAmount), symbol: currencySymbol)
            let formattedPct = "\(Int(abs(deltaPercent)))%"
            let direction = deltaAmount < 0 ? "less" : "more"
            return InsightMessagePayload(
                headline: "You're spending \(direction) on \(name).",
                supportingText: "\(formattedAmount) \(direction) (\(formattedPct)) than the comparable part of \(period.baselinePeriodPhrase).",
                emphasis: [.highlight(name), .highlight(formattedAmount)],
                actionTitle: hasDestination ? (candidate.actionTitle ?? "View \(name) →") : nil
            )
            
        case .categoryDriver(_, let name, let increase, _, _, let period):
            let formattedIncrease = formatCurrency(increase, symbol: currencySymbol)
            return InsightMessagePayload(
                headline: "\(name) is contributing to your spending increase.",
                supportingText: "\(name) is up \(formattedIncrease) versus the comparable part of \(period.baselinePeriodPhrase).",
                emphasis: [.highlight(name), .highlight(formattedIncrease)],
                actionTitle: hasDestination ? (candidate.actionTitle ?? "View \(name) →") : nil
            )

        case .categoryDominance(_, let name, let spent, let total, let sharePercent, _):
            let formattedShare = "\(Int(sharePercent))%"
            let formattedSpent = formatCurrency(spent, symbol: currencySymbol)
            let formattedTotal = formatCurrency(total, symbol: currencySymbol)
            return InsightMessagePayload(
                headline: "\(name) accounts for \(formattedShare) of your spending.",
                supportingText: "\(formattedSpent) of the \(formattedTotal) recorded in this period.",
                emphasis: [.highlight(name), .highlight(formattedShare)],
                actionTitle: hasDestination ? (candidate.actionTitle ?? "View \(name) →") : nil
            )
            
        case .categoryForecast(_, let name, let current, let projected, _, _):
            let formattedProjected = formatCurrency(projected, symbol: currencySymbol)
            let formattedCurrent = formatCurrency(current, symbol: currencySymbol)
            return InsightMessagePayload(
                headline: "\(name) could reach \(formattedProjected) this month.",
                supportingText: "\(formattedCurrent) recorded so far; estimate assumes the same daily pace.",
                emphasis: [.highlight(formattedProjected), .highlight(formattedCurrent)],
                actionTitle: hasDestination ? (candidate.actionTitle ?? "View \(name) →") : nil
            )
            
        case .transactionAnomaly(_, _, let name, let amount, let average, _, _):
            let formattedAmount = formatCurrency(amount, symbol: currencySymbol)
            let formattedAverage = formatCurrency(average, symbol: currencySymbol)
            return InsightMessagePayload(
                headline: "An unusually large \(name) expense.",
                supportingText: "\(formattedAmount), compared with a \(formattedAverage) average expense in this category.",
                emphasis: [.highlight(formattedAmount), .highlight(formattedAverage)],
                actionTitle: hasDestination ? (candidate.actionTitle ?? "View Transaction →") : nil
            )
            
        case .zeroSpendStreak(let streak):
            return InsightMessagePayload(
                headline: "\(daysWord(streak)) with no expenses logged.",
                supportingText: "Only recorded expenses are counted; add any missing entries.",
                emphasis: [.highlight(daysWord(streak))],
                actionTitle: hasDestination ? (candidate.actionTitle ?? "View spending →") : nil
            )
            
        case .zeroSpendWeekly(let zeroDays):
            return InsightMessagePayload(
                headline: "\(daysWord(zeroDays)) in the past seven days with no expenses logged.",
                supportingText: "Check whether anything is still missing from your log.",
                emphasis: [.highlight(daysWord(zeroDays))],
                actionTitle: hasDestination ? (candidate.actionTitle ?? "View spending →") : nil
            )
            
        case .weekendRhythm(_, _, _, let sharePercent):
            let formattedShare = "\(Int(sharePercent))%"
            return InsightMessagePayload(
                headline: "Weekends account for \(formattedShare) of your spending.",
                supportingText: "Based on expenses recorded on Saturdays and Sundays in this period.",
                emphasis: [.highlight(formattedShare)],
                actionTitle: hasDestination ? (candidate.actionTitle ?? "View spending →") : nil
            )
            
        case .subscriptionDoubleCharge(_, let name, let count, _):
            let formattedCount = "\(count) recorded expenses"
            return InsightMessagePayload(
                headline: "\(name) has multiple expenses logged on one day.",
                supportingText: "\(formattedCount). Check whether an entry was duplicated.",
                emphasis: [.highlight(name), .highlight(formattedCount)],
                actionTitle: hasDestination ? (candidate.actionTitle ?? "View \(name) →") : nil
            )
            
        case .subscriptionPriceChange(_, let name, let expected, let actual, let deltaPct):
            let formattedActual = formatCurrency(actual, symbol: currencySymbol)
            let formattedExpected = formatCurrency(expected, symbol: currencySymbol)
            let formattedPct = "\(deltaPct > 0 ? "+" : "")\(Int(deltaPct))%"
            return InsightMessagePayload(
                headline: "Your latest \(name) payment differs from its set price.",
                supportingText: "\(formattedActual) recorded versus \(formattedExpected) expected (\(formattedPct)).",
                emphasis: [.highlight(name), .highlight(formattedActual)],
                actionTitle: hasDestination ? (candidate.actionTitle ?? "View \(name) →") : nil
            )
            
        case .subscriptionOverdue(_, let name, let amount, let daysOverdue):
            let formattedAmount = formatCurrency(amount, symbol: currencySymbol)
            let dueText = daysAgoPhrase(daysOverdue)
            return InsightMessagePayload(
                headline: "\(name)’s renewal is unrecorded.",
                supportingText: "Expected \(formattedAmount) · \(dueText). Check whether it was paid.",
                emphasis: [.highlight(name), .highlight(formattedAmount)],
                actionTitle: hasDestination ? (candidate.actionTitle ?? "View \(name) →") : nil
            )
            
        case .subscriptionDue(_, let name, let amount, let daysUntil, _):
            let formattedAmount = formatCurrency(amount, symbol: currencySymbol)
            let dayText: String = {
                if daysUntil <= 0 { return "today" }
                if daysUntil == 1 { return "tomorrow" }
                return "in \(daysWord(daysUntil))"
            }()
            return InsightMessagePayload(
                headline: "\(name) is due \(dayText).",
                supportingText: "\(formattedAmount) is the expected charge.",
                emphasis: [.highlight(name), .highlight(dayText)],
                actionTitle: hasDestination ? (candidate.actionTitle ?? "View \(name) →") : nil
            )
            
        case .subscriptionCommitment(let count, let monthly):
            let formattedMonthly = formatCurrency(monthly, symbol: currencySymbol)
            let countText = count == 1 ? "1 subscription" : "\(count) subscriptions"
            return InsightMessagePayload(
                headline: "Your subscriptions add up to \(formattedMonthly) a month.",
                supportingText: "\(countText), with billing cycles converted to monthly amounts.",
                emphasis: [.highlight(formattedMonthly)],
                actionTitle: hasDestination ? (candidate.actionTitle ?? "View Subscriptions →") : nil
            )
            
        case .incomeShift(let current, let baseline, let deltaPercent, let period):
            let formattedPct = "\(Int(abs(deltaPercent)))%"
            let formattedCurrent = formatCurrency(current, symbol: currencySymbol)
            let formattedBaseline = formatCurrency(baseline, symbol: currencySymbol)
            let direction = deltaPercent > 0 ? "higher" : "lower"
            return InsightMessagePayload(
                headline: "Your recorded income is \(formattedPct) \(direction).",
                supportingText: "\(formattedCurrent) \(period.currentPeriodPhrase), versus \(formattedBaseline) \(period.baselinePeriodPhrase).",
                emphasis: [.highlight(formattedPct), .highlight(formattedCurrent)],
                actionTitle: hasDestination ? (candidate.actionTitle ?? "View Income →") : nil
            )
            
        case .incomeDiversification(let count):
            let placeWord = count == 1 ? "1 name" : "\(count) names"
            return InsightMessagePayload(
                headline: "Your income is recorded under \(placeWord).",
                supportingText: "Counts distinct income entry titles in this period.",
                emphasis: [.highlight(placeWord)],
                actionTitle: hasDestination ? (candidate.actionTitle ?? "View Income →") : nil
            )
            
        case .longTermCategoryTrend(_, let name, let months, _, let monthlyAvg, _):
            let formattedAvg = formatCurrency(monthlyAvg, symbol: currencySymbol)
            return InsightMessagePayload(
                headline: "\(name) leads your spending over \(months) months.",
                supportingText: "An average of \(formattedAvg) a month across this period.",
                emphasis: [.highlight(name), .highlight(formattedAvg)],
                actionTitle: hasDestination ? (candidate.actionTitle ?? "View \(name) →") : nil
            )
            
        case .seasonality(let peakMonth, _, _, let multiplier):
            let formattedMult = String(format: "%.1fx", multiplier)
            return InsightMessagePayload(
                headline: "\(peakMonth) had your highest recorded spending.",
                supportingText: "About \(formattedMult) your monthly average in the available history.",
                emphasis: [.highlight(peakMonth), .highlight(formattedMult)],
                actionTitle: hasDestination ? (candidate.actionTitle ?? "View spending →") : nil
            )
            
        case .subscriptionBudgetImpact(let name, _, let committedTotal, let budgetSharePct):
            let formattedTotal = formatCurrency(committedTotal, symbol: currencySymbol)
            let formattedShare = "\(Int(budgetSharePct))%"
            return InsightMessagePayload(
                headline: "\(name) raised what you pay every month.",
                supportingText: "Subscriptions now total \(formattedTotal) (\(formattedShare) of your budget).",
                emphasis: [.highlight(name), .highlight(formattedTotal)],
                actionTitle: hasDestination ? (candidate.actionTitle ?? "View Subscriptions →") : nil
            )
            
        case .anomalyDominance(_, let name, let anomalyAmount, let sharePct):
            let formattedAmount = formatCurrency(anomalyAmount, symbol: currencySymbol)
            let formattedShare = "\(Int(sharePct))%"
            return InsightMessagePayload(
                headline: "One \(formattedAmount) charge drove \(name).",
                supportingText: "That's \(formattedShare) of the category.",
                emphasis: [.highlight(formattedAmount), .highlight(name)],
                actionTitle: hasDestination ? (candidate.actionTitle ?? "View \(name) →") : nil
            )
        }
    }
    
    static func buildCompoundMessage(
        primary: InsightCandidate,
        driver: InsightCandidate,
        currencySymbol: String
    ) -> InsightMessagePayload {
        let primaryPayload = buildMessage(for: primary, currencySymbol: currencySymbol)
        let driverPayload = buildMessage(for: driver, currencySymbol: currencySymbol)
        
        let effectiveDestination = driver.destination ?? primary.destination
        let hasEffectiveDestination = effectiveDestination != nil
        let compoundActionTitle: String? = {
            guard hasEffectiveDestination else { return nil }
            return driver.actionTitle ?? primaryPayload.actionTitle
        }()
        
        return InsightMessagePayload(
            headline: primaryPayload.headline,
            // Retain the primary evidence as well as the category explanation.
            supportingText: [primaryPayload.supportingText, driverPayload.supportingText ?? driverPayload.headline]
                .compactMap { $0 }
                .joined(separator: " "),
            emphasis: primaryPayload.emphasis + driverPayload.emphasis,
            actionTitle: compoundActionTitle
        )
    }
    
    private static func formatCurrency(_ value: Double, symbol: String) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        let formatted = formatter.string(from: NSNumber(value: value)) ?? "\(Int(value))"
        return "\(symbol)\(formatted)"
    }
    
    private static func formatDateShort(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM d"
        return formatter.string(from: date)
    }
    
    static func daysWord(_ count: Int) -> String {
        abs(count) == 1 ? "1 day" : "\(count) days"
    }
    
    static func daysAgoPhrase(_ count: Int) -> String {
        if count <= 0 { return "due today" }
        if count == 1 { return "due 1 day ago" }
        return "due \(count) days ago"
    }
}
