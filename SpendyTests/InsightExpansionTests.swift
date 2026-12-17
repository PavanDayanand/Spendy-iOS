import XCTest
@testable import Spendy

final class InsightExpansionTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }
    private func date(_ day: Int, month: Int = 10) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12))!
    }
    private let category = Category(id: "food", label: "Food", sfSymbol: "fork.knife", colorHex: "")
    private func facts(scope: AnalyticsInsightContext.Scope = .category(id: "food")) -> InsightFacts {
        let transactions = [2, 5, 8].enumerated().map {
            Transaction(title: "Expense \($0.offset)", amount: Double(($0.offset + 1) * 100),
                categoryId: "food", accountId: "cash", date: date($0.element))
        }
        return InsightFactsExtractor.extractFacts(transactions: transactions, budget: Budget(), categories: [category],
            subscriptions: [], context: .standard(period: .month, scope: scope, referenceDate: date(10), calendar: calendar), calendar: calendar)
    }

    private func message(_ evidence: InsightEvidence, period: InsightPeriod = .month) -> InsightMessagePayload {
        InsightMessageBuilder.buildMessage(for: candidate(evidence, period: period), currencySymbol: "₹")
    }

    private func candidate(_ evidence: InsightEvidence, period: InsightPeriod = .month) -> InsightCandidate {
        InsightCandidate(id: "copy", semanticKey: "copy", family: .spending, kind: .observation,
            surfaceAffinity: [.analytics], period: period, confidence: 1, severity: 0.5, evidence: evidence)
    }

    func testPaceExplainsProjectionAndComparisonForBothDirections() {
        for (delta, projected, direction) in [(20.0, 1200.0, "more"), (-20.0, 800.0, "less")] {
            let output = message(.spendingVelocity(currentSpend: 400, baselineSpend: 1000,
                deltaPercent: delta, projectedMonthSpend: projected, daysElapsed: 10, period: .custom), period: .custom)
            XCTAssertTrue(output.headline.contains("on pace"))
            XCTAssertTrue(output.headline.contains("20% \(direction)"))
            XCTAssertTrue(output.supportingText!.contains("₹1,000 previous period"))
            XCTAssertTrue(output.supportingText!.contains("at this pace"))
            XCTAssertFalse(output.supportingText!.contains("this month"))
        }
    }

    func testBudgetExplainsRecordedSpendingAndConditionalEstimate() {
        let exceeded = message(.budgetExceeded(limit: 1000, spent: 1250, excessAmount: 250))
        XCTAssertTrue(exceeded.headline.contains("₹250"))
        XCTAssertTrue(exceeded.supportingText!.contains("₹1,250 recorded"))
        XCTAssertTrue(exceeded.supportingText!.contains("₹1,000 limit"))
        let pacing = message(.budgetPacing(limit: 1000, spent: 800, percentSpent: 80,
            overPacePercent: 40, daysToExhaustion: 2, exhaustionDate: date(15),
            safeDailyRemaining: 10, daysRemaining: 20))
        XCTAssertTrue(pacing.headline.contains("may run out"))
        XCTAssertTrue(pacing.supportingText!.contains("current pace"))
        XCTAssertTrue(pacing.supportingText!.contains("₹10 a day"))
        XCTAssertTrue(pacing.supportingText!.contains("20 days"))
    }

    func testCategoryExplanationUsesComparableRangeAndActualAmounts() {
        let output = message(.categoryTrend(categoryId: "food", categoryName: "Food",
            currentAmount: 800, baselineAmount: 1200, deltaAmount: -400,
            deltaPercent: -33, period: .week), period: .week)
        XCTAssertTrue(output.headline.contains("less on Food"))
        XCTAssertTrue(output.supportingText!.contains("₹400 less"))
        XCTAssertTrue(output.supportingText!.contains("comparable part of last week"))
        let share = message(.categoryDominance(categoryId: "food", categoryName: "Food",
            categorySpend: 400, totalSpend: 1000, sharePercent: 40, period: .month))
        XCTAssertTrue(share.supportingText!.contains("₹400"))
        XCTAssertTrue(share.supportingText!.contains("₹1,000"))
        XCTAssertFalse(share.headline.contains("biggest"), "A 40% share need not be the largest category.")
    }

    func testSubscriptionExplainsRecordedPaymentWithoutClaimingNewPrice() {
        let output = message(.subscriptionPriceChange(subscriptionId: "music", subscriptionName: "Music",
            expectedAmount: 100, actualAmount: 120, deltaPercent: 20))
        XCTAssertTrue(output.headline.contains("payment"))
        XCTAssertTrue(output.supportingText!.contains("₹120 recorded"))
        XCTAssertTrue(output.supportingText!.contains("₹100 expected"))
        XCTAssertFalse(output.headline.contains("now costs"))
        let commitment = message(.subscriptionCommitment(activeCount: 3, monthlyCommitted: 300))
        XCTAssertTrue(commitment.supportingText!.contains("3 subscriptions"))
        XCTAssertTrue(commitment.supportingText!.contains("monthly amounts"))
        XCTAssertFalse(commitment.supportingText!.contains("locked in"))
    }

    func testCompoundExplanationRetainsProjectionAndDriverEvidence() {
        let primary = candidate(.spendingVelocity(currentSpend: 600, baselineSpend: 1000,
            deltaPercent: 20, projectedMonthSpend: 1200, daysElapsed: 10, period: .month))
        let driver = candidate(.categoryDriver(categoryId: "food", categoryName: "Food",
            categoryIncrease: 200, totalIncrease: 300, driverSharePercent: 67, period: .month))
        let output = InsightMessageBuilder.buildCompoundMessage(primary: primary, driver: driver, currencySymbol: "₹")
        XCTAssertTrue(output.supportingText!.contains("₹1,200"))
        XCTAssertTrue(output.supportingText!.contains("at this pace"))
        XCTAssertTrue(output.supportingText!.contains("Food is up ₹200"))
        XCTAssertTrue(output.supportingText!.contains("comparable part of last month"))
    }

    func testHistoryDoesNotImplyRecurringSeasonalityOrMonthlyWinner() {
        let peak = message(.seasonality(peakMonthName: "December", peakMonthSpend: 1800,
            averageMonthSpend: 1000, multiplier: 1.8))
        XCTAssertTrue(peak.headline.contains("recorded"))
        XCTAssertFalse(peak.headline.contains("usually"))
        XCTAssertTrue(peak.supportingText!.contains("monthly average"))
        let trend = message(.longTermCategoryTrend(categoryId: "food", categoryName: "Food",
            monthsCount: 3, direction: "largest", monthlyAverage: 300, totalSpend: 900))
        XCTAssertTrue(trend.headline.contains("over 3 months"))
        XCTAssertTrue(trend.supportingText!.contains("average"))
    }

    @MainActor func testCategoryCanShowSeveralDistinctFactsFromOneFamily() {
        let output = InsightDecisionEngine().evaluate(facts: facts(), surface: .category(id: "food"))
        XCTAssertGreaterThanOrEqual(output.count, 4)
        XCTAssertLessThanOrEqual(output.count, 5)
        XCTAssertTrue(output.contains { $0.candidateId.hasPrefix("largest_expense") })
        XCTAssertTrue(output.contains { $0.candidateId.hasPrefix("average_expense") })
        XCTAssertTrue(output.contains { $0.candidateId.hasPrefix("active_spending_days") })
    }

    @MainActor func testCapAppliesEvenToCriticalCandidates() {
        let output = InsightDecisionEngine(rules: [ManyCriticalInsights()]).evaluate(facts: facts(), surface: .category(id: "food"))
        XCTAssertEqual(output.count, 5)
        XCTAssertEqual(Set(output.map(\.id)).count, 5)
    }

    @MainActor func testOutliersRespectDatesTypeAndScope() {
        var transactions = (1...5).map { Transaction(title: "Food", amount: 10, categoryId: "food", accountId: "cash", date: date($0)) }
        let invalid = [
            Transaction(title: "Old", amount: 999, categoryId: "food", accountId: "cash", date: date(5, month: 9)),
            Transaction(title: "Future", amount: 999, categoryId: "food", accountId: "cash", date: date(20)),
            Transaction(title: "Income", amount: 999, type: .income, categoryId: "food", accountId: "cash", date: date(5)),
            Transaction(title: "Other account", amount: 999, categoryId: "food", accountId: "bank", date: date(5))
        ]
        transactions += invalid
        let facts = InsightFactsExtractor.extractFacts(transactions: transactions, budget: Budget(), categories: [category],
            subscriptions: [], context: .standard(period: .month, scope: .account(id: "cash"), referenceDate: date(10), calendar: calendar), calendar: calendar)
        let output = CategoryAnomalyRule().evaluate(facts: facts, context: InsightEvaluationContext(surface: .analytics, period: .month, currencySymbol: "₹", now: date(10)))
        XCTAssertTrue(output.isEmpty)
        let details = SpendingDetailRule().evaluate(facts: facts, context: InsightEvaluationContext(surface: .analytics, period: .month, currencySymbol: "₹", now: date(10)))
        XCTAssertFalse(details.contains { candidate in
            if case .largestExpense(let id, _, _, _) = candidate.evidence { return invalid.contains { $0.id == id } }
            return false
        })
    }

    @MainActor func testBudgetAllowanceIncludesTodayAndExactExhaustionDay() {
        let txs = [Transaction(title: "Food", amount: 500, categoryId: "food", accountId: "cash", date: date(5))]
        let facts = InsightFactsExtractor.extractFacts(transactions: txs,
            budget: Budget(amount: 1000, isActive: true), categories: [category], subscriptions: [],
            context: .standard(period: .month, referenceDate: date(10), calendar: calendar), calendar: calendar)
        XCTAssertEqual(facts.elapsedDays, 10)
        XCTAssertEqual(facts.remainingDays, 22)
        XCTAssertEqual(facts.budgetSafeDailyRemaining, 500 / 22, accuracy: 0.01)
        XCTAssertEqual(calendar.component(.day, from: facts.budgetExhaustionDate!), 20)
    }

    @MainActor func testHistoricalPeriodsDoNotMakeFuturePaceClaims() {
        let context = AnalyticsInsightContext.standard(period: .month, referenceDate: date(10), calendar: calendar)
        let historical = AnalyticsInsightContext(period: .month, startDate: context.baselineStartDate, endDate: context.baselineEndDate,
            baselineStartDate: date(1, month: 8), baselineEndDate: date(31, month: 8), referenceDate: date(10))
        let transactions = [5, 8].map { Transaction(title: "Food", amount: 100, categoryId: "food", accountId: "cash", date: date($0, month: 9)) }
            + [Transaction(title: "Old", amount: 50, categoryId: "food", accountId: "cash", date: date(5, month: 8))]
        let facts = InsightFactsExtractor.extractFacts(transactions: transactions, budget: Budget(), categories: [category], subscriptions: [], context: historical, calendar: calendar)
        XCTAssertTrue(SpendingVelocityRule().evaluate(facts: facts,
            context: InsightEvaluationContext(surface: .analytics, period: .month, currencySymbol: "₹", now: date(10))).isEmpty)
    }
    @MainActor func testWeeklySubscriptionRenewalsAreNotDuplicateBilling() {
        let sub = Subscription(name: "Music", amount: 10, cycle: .weekly, nextBillingDate: date(20))
        let txs = [2, 9].map { Transaction(title: "Renewal", amount: 10, categoryId: "food", accountId: "cash", date: date($0), subscriptionId: sub.id.uuidString) }
        let facts = InsightFactsExtractor.extractFacts(transactions: txs, budget: Budget(), categories: [category], subscriptions: [sub],
            context: .standard(period: .month, referenceDate: date(10), calendar: calendar), calendar: calendar)
        XCTAssertEqual(facts.subscriptionExpensesInPeriod.count, 2)
        XCTAssertFalse(SubscriptionRule().evaluate(facts: facts,
            context: InsightEvaluationContext(surface: .subscriptions, period: .month, currencySymbol: "₹", now: date(10)))
            .contains { $0.semanticKey == "sub_double_billing" })
    }

    @MainActor func testComparableCutoffRetainsFractionalSeconds() {
        let now = date(10).addingTimeInterval(0.75)
        let context = AnalyticsInsightContext.standard(period: .month, referenceDate: now, calendar: calendar)
        XCTAssertEqual(InsightComparison.baselineEnd(context: context, calendar: calendar), date(10, month: 9).addingTimeInterval(0.75))
    }

}

private struct ManyCriticalInsights: InsightRule {
    let id = "cap_fixture"
    let family = InsightFamily.category
    let supportedPeriods: Set<InsightPeriod> = [.month]
    func evaluate(facts: InsightFacts, context: InsightEvaluationContext) -> [InsightCandidate] {
        (0..<9).map { index in
            InsightCandidate(id: "critical_\(index)", semanticKey: "critical_\(index)", family: .spending,
                kind: .warning, surfaceAffinity: [.category(id: "food")], period: .month,
                confidence: 1, severity: 1, relevance: 1, actionability: 0, materiality: 1,
                evidence: .recordedSpending(total: Double(index), count: 3, period: .month), isCritical: true)
        }
    }
}
