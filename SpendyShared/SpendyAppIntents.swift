//
//  SpendyAppIntents.swift
//  Spendy
//
//  Siri / Shortcuts / Action Button / Control Center intents & shared entities.
//

import AppIntents
import SwiftUI
import UIKit
import WidgetKit

// MARK: - Errors

enum SpendyIntentError: Error, CustomLocalizedStringResourceConvertible {
    case invalidAmount
    case missingCategory
    case missingAccount
    case sameTransferAccount
    case storageUnavailable

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .invalidAmount:
            "Enter an amount greater than zero."
        case .missingCategory:
            "Choose a category."
        case .missingAccount:
            "Choose an account."
        case .sameTransferAccount:
            "Choose two different accounts for a transfer."
        case .storageUnavailable:
            "Open Spendy to recover your data or retry saving before logging another transaction."
        }
    }
}

// MARK: - Enums

nonisolated enum TransactionTypeAppEnum: String, AppEnum, Sendable {
    case expense = "Expense"
    case income = "Income"

    static var typeDisplayRepresentation = TypeDisplayRepresentation("Type")

    static var caseDisplayRepresentations: [TransactionTypeAppEnum: DisplayRepresentation] = [
        .expense: DisplayRepresentation(title: "Expense", image: .init(systemName: "arrow.up.right")),
        .income: DisplayRepresentation(title: "Income", image: .init(systemName: "arrow.down.left"))
    ]
}

nonisolated enum TransactionKindAppEnum: String, AppEnum, Sendable {
    case expense = "Expense"
    case income = "Income"
    case transfer = "Transfer"

    static var typeDisplayRepresentation = TypeDisplayRepresentation("Transaction Type")

    static var caseDisplayRepresentations: [TransactionKindAppEnum: DisplayRepresentation] = [
        .expense: DisplayRepresentation(title: "Expense", image: .init(systemName: "arrow.up.right")),
        .income: DisplayRepresentation(title: "Income", image: .init(systemName: "arrow.down.left")),
        .transfer: DisplayRepresentation(title: "Transfer", image: .init(systemName: "arrow.left.arrow.right"))
    ]
}

nonisolated enum SpendingPeriodAppEnum: String, AppEnum, Sendable {
    case today
    case week
    case month

    static var typeDisplayRepresentation = TypeDisplayRepresentation("Period")
    static var caseDisplayRepresentations: [SpendingPeriodAppEnum: DisplayRepresentation] = [
        .today: DisplayRepresentation(title: "Today"),
        .week: DisplayRepresentation(title: "Last 7 days"),
        .month: DisplayRepresentation(title: "This month")
    ]

    var spokenName: String {
        switch self {
        case .today: "today"
        case .week: "in the last seven days"
        case .month: "this month"
        }
    }

    var cardTitle: String {
        switch self {
        case .today: "Spent today"
        case .week: "Spent last 7 days"
        case .month: "Spent this month"
        }
    }
}

// MARK: - Entities & Queries

nonisolated struct CategoryAppEntity: IndexedEntity, Identifiable, Sendable {
    static var defaultQuery = CategoryAppEntityQuery()
    static var typeDisplayRepresentation = TypeDisplayRepresentation("Category")

    var id: String
    var name: String
    var sfSymbol: String
    var colorHex: String
    var isExpense: Bool

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: isExpense ? "Expense" : "Income",
            image: .init(systemName: sfSymbol)
        )
    }
}

nonisolated struct CategoryAppEntityQuery: EntityStringQuery, Sendable {
    @IntentParameterDependency<LogTransactionIntent>(\.$type)
    var logIntent

    func entities(for identifiers: [String]) async throws -> [CategoryAppEntity] {
        let lookup = Dictionary(uniqueKeysWithValues: WidgetDataManager.shared.loadCategories().map { ($0.id, $0) })
        return identifiers.compactMap { id in lookup[id].map(makeEntity) }
    }

    func suggestedEntities() async throws -> [CategoryAppEntity] {
        let type = logIntent?.type
        return WidgetDataManager.shared.loadCategories()
            .filter { record in
                guard !record.isHidden else { return false }
                if type == .income { return !record.isExpense }
                if type == .expense { return record.isExpense }
                return true
            }
            .sorted { $0.order < $1.order }
            .map(makeEntity)
    }

    func entities(matching string: String) async throws -> [CategoryAppEntity] {
        let query = string.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let suggested = try await suggestedEntities()
        guard !query.isEmpty else { return suggested }
        return suggested.filter { $0.name.lowercased().contains(query) }
    }

    func makeEntity(_ record: WidgetCategoryRecord) -> CategoryAppEntity {
        CategoryAppEntity(
            id: record.id,
            name: record.name,
            sfSymbol: record.sfSymbol,
            colorHex: record.colorHex,
            isExpense: record.isExpense
        )
    }
}

nonisolated struct AccountAppEntity: IndexedEntity, Identifiable, Sendable {
    static var defaultQuery = AccountAppEntityQuery()
    static var typeDisplayRepresentation = TypeDisplayRepresentation("Account")

    var id: String
    var name: String
    var sfSymbol: String
    var colorHex: String
    var balance: Double?
    var accountType: String?

    var displayRepresentation: DisplayRepresentation {
        let subtitleText: String? = {
            let symbol = WidgetDataManager.shared.loadSnapshot().currencySymbol
            if let balance {
                let formatted = SpendyWidgetFormat.amount(balance, symbol: symbol, decimals: balance.rounded() == balance ? 0 : 2)
                return balance < 0 ? "-\(formatted)" : formatted
            }
            return accountType?.capitalized
        }()
        return DisplayRepresentation(
            title: "\(name)",
            subtitle: subtitleText.map { LocalizedStringResource(stringLiteral: $0) },
            image: .init(systemName: sfSymbol)
        )
    }
}

nonisolated struct AccountAppEntityQuery: EntityStringQuery, Sendable {
    func entities(for identifiers: [String]) async throws -> [AccountAppEntity] {
        let lookup = Dictionary(uniqueKeysWithValues: WidgetDataManager.shared.loadAccounts().map { ($0.id, $0) })
        return identifiers.compactMap { id in lookup[id].map(makeEntity) }
    }

    func suggestedEntities() async throws -> [AccountAppEntity] {
        WidgetDataManager.shared.loadAccounts()
            .sorted { $0.order < $1.order }
            .map(makeEntity)
    }

    func entities(matching string: String) async throws -> [AccountAppEntity] {
        let query = string.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let suggested = try await suggestedEntities()
        guard !query.isEmpty else { return suggested }
        return suggested.filter { $0.name.lowercased().contains(query) }
    }

    func makeEntity(_ record: WidgetAccountRecord) -> AccountAppEntity {
        AccountAppEntity(
            id: record.id,
            name: record.name,
            sfSymbol: record.sfSymbol,
            colorHex: record.colorHex,
            balance: record.balance,
            accountType: record.accountType
        )
    }
}

nonisolated struct SubscriptionAppEntity: IndexedEntity, Identifiable, Sendable {
    static var defaultQuery = SubscriptionAppEntityQuery()
    static var typeDisplayRepresentation = TypeDisplayRepresentation("Subscription")

    var id: String
    var name: String
    var amount: Double
    var cycle: String
    var renewalDate: Date
    var sfSymbol: String
    var isTrial: Bool
    var isPaused: Bool
    var isCancelled: Bool

    var displayRepresentation: DisplayRepresentation {
        let symbol = WidgetDataManager.shared.loadSnapshot().currencySymbol
        let amountText = SpendyWidgetFormat.amount(amount, symbol: symbol, decimals: amount.rounded() == amount ? 0 : 2)
        let dueText = SpendyIntentLogic.dueDescription(for: renewalDate, isTrial: isTrial, isPaused: isPaused, isCancelled: isCancelled)
        return DisplayRepresentation(
            title: "\(name)",
            subtitle: "\(amountText) · \(dueText)",
            image: .init(systemName: sfSymbol)
        )
    }
}

nonisolated struct SubscriptionAppEntityQuery: EntityStringQuery, Sendable {
    func entities(for identifiers: [String]) async throws -> [SubscriptionAppEntity] {
        let lookup = Dictionary(uniqueKeysWithValues: allRecords().map { ($0.id, $0) })
        return identifiers.compactMap { id in lookup[id].map(makeEntity) }
    }

    func suggestedEntities() async throws -> [SubscriptionAppEntity] {
        allRecords()
            .filter { !$0.isCancelled }
            .sorted { $0.renewalDate < $1.renewalDate }
            .map(makeEntity)
    }

    func entities(matching string: String) async throws -> [SubscriptionAppEntity] {
        let query = string.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let suggested = try await suggestedEntities()
        guard !query.isEmpty else { return suggested }
        return suggested.filter { $0.name.lowercased().contains(query) }
    }

    private func allRecords() -> [WidgetSubscriptionRecord] {
        let stored = WidgetDataManager.shared.loadSubscriptions()
        if !stored.isEmpty { return stored }
        return WidgetDataManager.shared.loadSnapshot().subscriptions.map {
            WidgetSubscriptionRecord(
                id: $0.id,
                name: $0.name,
                amount: $0.amount,
                cycle: "Monthly",
                renewalDate: $0.renewalDate,
                sfSymbol: $0.sfSymbol,
                colorHex: $0.colorHex,
                isTrial: $0.isTrial,
                isPaused: false,
                isCancelled: false
            )
        }
    }

    func makeEntity(_ record: WidgetSubscriptionRecord) -> SubscriptionAppEntity {
        SubscriptionAppEntity(
            id: record.id,
            name: record.name,
            amount: record.amount,
            cycle: record.cycle,
            renewalDate: record.renewalDate,
            sfSymbol: record.sfSymbol,
            isTrial: record.isTrial,
            isPaused: record.isPaused,
            isCancelled: record.isCancelled
        )
    }
}

// MARK: - Open Intents

struct OpenCategoryIntent: OpenIntent {
    static var title: LocalizedStringResource = "Open Category"

    @Parameter(title: "Category")
    var target: CategoryAppEntity

    init() {}

    init(target: CategoryAppEntity) {
        self.target = target
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        QuickActionManager.shared.targetTab = .home
        QuickActionManager.shared.requestedCategoryId = target.id
        #endif
        return .result()
    }
}

struct OpenAccountIntent: OpenIntent {
    static var title: LocalizedStringResource = "Open Account"

    @Parameter(title: "Account")
    var target: AccountAppEntity

    init() {}

    init(target: AccountAppEntity) {
        self.target = target
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        QuickActionManager.shared.targetTab = .home
        QuickActionManager.shared.requestedAccountId = target.id
        #endif
        return .result()
    }
}

struct OpenSubscriptionIntent: OpenIntent {
    static var title: LocalizedStringResource = "Open Subscription"

    @Parameter(title: "Subscription")
    var target: SubscriptionAppEntity

    init() {}

    init(target: SubscriptionAppEntity) {
        self.target = target
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        QuickActionManager.shared.targetTab = .home
        QuickActionManager.shared.requestedSubscriptionId = target.id
        #endif
        return .result()
    }
}

// MARK: - Shared Intent Logic

enum SpendyIntentLogic {
    nonisolated static func dueDescription(for date: Date, isTrial: Bool, isPaused: Bool, isCancelled: Bool, now: Date = Date()) -> String {
        if isCancelled { return "Cancelled" }
        if isPaused { return "Paused" }
        let calendar = Calendar.current
        let startNow = calendar.startOfDay(for: now)
        let startDue = calendar.startOfDay(for: date)
        let days = calendar.dateComponents([.day], from: startNow, to: startDue).day ?? 0
        let prefix = isTrial ? "Trial ends " : ""
        if days < 0 { return "\(prefix)overdue" }
        if days == 0 { return "\(prefix)due today" }
        if days == 1 { return "\(prefix)due tomorrow" }
        if days <= 7 { return "\(prefix)in \(days) days" }
        return "\(prefix)\(date.formatted(.dateTime.month(.abbreviated).day()))"
    }

    nonisolated static func formatAmount(_ value: Double, symbol: String) -> String {
        SpendyWidgetFormat.amount(value, symbol: symbol, decimals: value.rounded() == value ? 0 : 2)
    }

    @MainActor
    static func saveTransaction(
        kind: TransactionKindAppEnum,
        amount: Double,
        title: String?,
        category: CategoryAppEntity?,
        account: AccountAppEntity?,
        destinationAccount: AccountAppEntity?,
        date: Date,
        note: String?
    ) throws -> (dialog: String, snippet: TransactionSnippetView) {
        guard amount > 0, amount.isFinite else { throw SpendyIntentError.invalidAmount }
        let cleanAmount = abs(amount)
        let trimmedTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNote = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveNote = (trimmedNote?.isEmpty == false) ? trimmedNote : nil
        let symbol = currentCurrencySymbol()
        let formatted = formatAmount(cleanAmount, symbol: symbol)

        if kind == .transfer {
            guard let source = account ?? resolveDefaultAccount() else { throw SpendyIntentError.missingAccount }
            guard let destination = destinationAccount else { throw SpendyIntentError.missingAccount }
            guard source.id != destination.id else { throw SpendyIntentError.sameTransferAccount }

            #if WIDGET_EXTENSION
            WidgetDataManager.shared.recordTransfer(
                amount: cleanAmount,
                fromAccountId: source.id,
                fromAccountName: source.name,
                toAccountId: destination.id,
                toAccountName: destination.name,
                fromSymbol: source.sfSymbol,
                fromColorHex: source.colorHex,
                note: effectiveNote ?? trimmedTitle
            )
            #else
            let store = ExpenseStore.shared
            guard store.loadError == nil else { throw SpendyIntentError.storageUnavailable }
            store.ingestPendingWidgetTransactions()
            store.addTransactionFromIntent(
                Transaction(
                    title: (trimmedTitle?.isEmpty == false) ? trimmedTitle! : "\(source.name) → \(destination.name)",
                    amount: cleanAmount,
                    type: .transfer,
                    categoryId: "",
                    accountId: source.id,
                    toAccountId: destination.id,
                    date: date,
                    notes: effectiveNote
                )
            )
            guard store.persistenceError == nil else { throw SpendyIntentError.storageUnavailable }
            #endif

            let displayTitle = "\(source.name) → \(destination.name)"
            return (
                "Transferred \(formatted) from \(source.name) to \(destination.name).",
                TransactionSnippetView(
                    amountText: formatted,
                    title: displayTitle,
                    symbol: "arrow.left.arrow.right",
                    subtitle: subtitleText(kindLabel: "Transfer", accountName: nil, date: date)
                )
            )
        }

        guard let category else { throw SpendyIntentError.missingCategory }
        let isExpense = kind == .expense
        let resolvedAccount = account ?? resolveDefaultAccount()
        let accountId = resolvedAccount?.id ?? "cash"
        let displayTitle = (trimmedTitle?.isEmpty == false)
            ? trimmedTitle!
            : (effectiveNote ?? category.name)

        #if WIDGET_EXTENSION
        WidgetDataManager.shared.recordLoggedTransaction(
            amount: cleanAmount,
            isExpense: isExpense,
            categoryId: category.id,
            categoryName: category.name,
            categorySymbol: category.sfSymbol,
            categoryColorHex: category.colorHex,
            accountId: accountId,
            date: date,
            note: effectiveNote ?? ((displayTitle != category.name) ? displayTitle : nil)
        )
        #else
        let store = ExpenseStore.shared
        guard store.loadError == nil else { throw SpendyIntentError.storageUnavailable }
        store.ingestPendingWidgetTransactions()
        let finalAccountId = store.accounts.first(where: { $0.id == accountId })?.id
            ?? store.accounts.first(where: { $0.id == "cash" })?.id
            ?? store.accounts.first?.id
            ?? accountId
        store.addTransactionFromIntent(
            Transaction(
                title: displayTitle,
                amount: cleanAmount,
                type: isExpense ? .expense : .income,
                categoryId: category.id,
                accountId: finalAccountId,
                date: date,
                notes: effectiveNote
            )
        )
        guard store.persistenceError == nil else { throw SpendyIntentError.storageUnavailable }
        #endif

        let accountLabel = resolvedAccount?.name
        let kindLabel = isExpense ? "Expense logged" : "Income logged"
        return (
            "Logged \(formatted) for \(displayTitle)\(accountLabel.map { " on \($0)" } ?? "").",
            TransactionSnippetView(
                amountText: formatted,
                title: displayTitle,
                symbol: category.sfSymbol,
                subtitle: subtitleText(kindLabel: kindLabel, accountName: accountLabel, date: date)
            )
        )
    }

    @MainActor
    static func resolveDefaultAccount() -> AccountAppEntity? {
        let accounts = WidgetDataManager.shared.loadAccounts()
        let defaultId = WidgetDataManager.shared.loadSnapshot().defaultAccountId
        let chosen = accounts.first(where: { $0.id == defaultId })
            ?? accounts.first(where: { $0.id == "cash" })
            ?? accounts.first
        return chosen.map { AccountAppEntityQuery().makeEntity($0) }
    }

    @MainActor
    static func currentCurrencySymbol() -> String {
        #if WIDGET_EXTENSION
        WidgetDataManager.shared.loadSnapshot().currencySymbol
        #else
        ExpenseStore.shared.currencySymbol
        #endif
    }

    private static func subtitleText(kindLabel: String, accountName: String?, date: Date) -> String {
        var parts = [kindLabel]
        if let accountName, !accountName.isEmpty { parts.append(accountName) }
        if !Calendar.current.isDateInToday(date) {
            parts.append(date.formatted(.dateTime.month(.abbreviated).day()))
        }
        return parts.joined(separator: " · ")
    }

    @MainActor
    static func spendingSummary(
        period: SpendingPeriodAppEnum,
        startDate: Date? = nil,
        endDate: Date? = nil,
        category: CategoryAppEntity? = nil,
        account: AccountAppEntity? = nil,
        type: TransactionTypeAppEnum = .expense
    ) -> (amount: Double, dialog: String, view: SpendingSummarySnippetView) {
        let symbol = currentCurrencySymbol()
        let calendar = Calendar.current
        let now = Date()

        #if !WIDGET_EXTENSION
        let store = ExpenseStore.shared
        let resolvedBounds: (start: Date, end: Date, label: String, spoken: String) = {
            if let startDate {
                let start = calendar.startOfDay(for: startDate)
                let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: endDate ?? startDate)) ?? now
                let label = calendar.isDate(start, inSameDayAs: endDate ?? startDate)
                    ? start.formatted(.dateTime.month(.abbreviated).day())
                    : "\(start.formatted(.dateTime.month(.abbreviated).day())) – \((endDate ?? startDate).formatted(.dateTime.month(.abbreviated).day()))"
                return (start, end, label, "from \(label)")
            }
            switch period {
            case .today:
                let start = calendar.startOfDay(for: now)
                return (start, now, "Today", "today")
            case .week:
                let start = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now)) ?? now
                return (start, now, "Last 7 days", "in the last seven days")
            case .month:
                let start = calendar.dateInterval(of: .month, for: now)?.start ?? now
                return (start, now, "This month", "this month")
            }
        }()

        let targetType: TransactionType = (type == .income) ? .income : .expense
        let matching = store.transactions.filter { tx in
            guard tx.type == targetType, tx.date >= resolvedBounds.start, tx.date <= resolvedBounds.end else { return false }
            if let category, tx.categoryId != category.id { return false }
            if let account, tx.accountId != account.id { return false }
            return true
        }
        let total = matching.reduce(0.0) { $0 + $1.amount }
        let grouped = Dictionary(grouping: matching, by: \.categoryId)
        let breakdown: [SnippetCategoryBreakdownItem] = grouped.compactMap { catId, txs in
            guard let cat = store.categories.first(where: { $0.id == catId }) else { return nil }
            let sum = txs.reduce(0.0) { $0 + $1.amount }
            return SnippetCategoryBreakdownItem(
                id: catId,
                name: cat.label,
                symbol: cat.sfSymbol,
                amountText: formatAmount(sum, symbol: symbol),
                share: total > 0 ? sum / total : 0
            )
        }
        .sorted { lhs, rhs in lhs.share > rhs.share }

        let formatted = formatAmount(total, symbol: symbol)
        var titleParts = [type == .income ? "Income" : "Spending", resolvedBounds.label]
        if let category { titleParts = [category.name, resolvedBounds.label] }
        else if let account { titleParts = [account.name, resolvedBounds.label] }

        let scopePhrase = [
            category.map { "on \($0.name)" },
            account.map { "from \($0.name)" }
        ].compactMap { $0 }.joined(separator: " ")
        let verb = type == .income ? "received" : "spent"
        let dialog = scopePhrase.isEmpty
            ? "You \(verb) \(formatted) \(resolvedBounds.spoken)."
            : "You \(verb) \(formatted) \(scopePhrase) \(resolvedBounds.spoken)."
        let subtitle = matching.isEmpty
            ? "No matching transactions."
            : "\(matching.count) \(matching.count == 1 ? "transaction" : "transactions")"
        let view = SpendingSummarySnippetView(
            title: titleParts.joined(separator: " · "),
            totalText: formatted,
            subtitle: subtitle,
            symbol: category?.sfSymbol ?? account?.sfSymbol ?? (type == .income ? "arrow.down.left" : "chart.bar"),
            breakdown: category == nil ? breakdown : []
        )
        return (total, dialog, view)
        #else
        let snapshot = WidgetDataManager.shared.loadSnapshot()
        let total: Double
        if let category {
            total = snapshot.categorySpending.first(where: { $0.id == category.id })?.amount ?? 0
        } else {
            switch period {
            case .today: total = (type == .income) ? snapshot.todayIncome : snapshot.todayTotal
            case .week: total = snapshot.weeklySpending.reduce(0) { $0 + $1.amount }
            case .month: total = snapshot.monthTotal
            }
        }
        let formatted = formatAmount(total, symbol: symbol)
        let breakdown: [SnippetCategoryBreakdownItem] = category == nil
            ? snapshot.topCategories.map { item in
                SnippetCategoryBreakdownItem(
                    id: item.id,
                    name: item.name,
                    symbol: item.sfSymbol,
                    amountText: formatAmount(item.amount, symbol: symbol),
                    share: total > 0 ? item.amount / total : 0
                )
            }
            : []
        let dialog = category.map { "You spent \(formatted) on \($0.name) this month." }
            ?? "You spent \(formatted) \(period.spokenName)."
        let view = SpendingSummarySnippetView(
            title: category.map { "\($0.name) · This month" } ?? period.cardTitle,
            totalText: formatted,
            subtitle: snapshot.pacingCaption,
            symbol: category?.sfSymbol ?? "chart.bar",
            breakdown: breakdown
        )
        return (total, dialog, view)
        #endif
    }

    @MainActor
    static func budgetStatus() -> (amount: Double, dialog: String, view: BudgetStatusSnippetView) {
        #if !WIDGET_EXTENSION
        let store = ExpenseStore.shared
        let budgetLimit = store.budgetTargetAmount(for: store.budget.period)
        let symbol = store.currencySymbol
        guard store.budget.isActive, budgetLimit > 0 else {
            return (
                0,
                "You haven’t set a budget in Spendy yet.",
                BudgetStatusSnippetView(
                    headlineAmount: "No Budget",
                    statusTitle: "Budget",
                    caption: "Set a monthly or cycle budget in Spendy to track your pace.",
                    progress: 0,
                    isOverBudget: false,
                    hasBudget: false
                )
            )
        }
        let spent = store.budgetCycleExpenses
        let remaining = max(0, budgetLimit - spent)
        let overage = max(0, spent - budgetLimit)
        let progress = min(1, max(0, spent / budgetLimit))
        let daysLeft = store.budgetDaysLeft
        let dailyPace = daysLeft > 0 ? remaining / Double(daysLeft) : remaining
        let isOver = overage > 0
        let amount = isOver ? overage : remaining
        let formatted = formatAmount(amount, symbol: symbol)
        let limitFormatted = formatAmount(budgetLimit, symbol: symbol)
        let dialog = isOver
            ? "You are \(formatted) over budget."
            : "You have \(formatted) left for this budget cycle, with \(daysLeft) days remaining."
        let pacing = isOver
            ? "Over your \(limitFormatted) limit"
            : "\(SpendyWidgetFormat.compactAmount(dailyPace, symbol: symbol)) per day left"
        let caption = "\(pacing) · \(daysLeft) days left of \(limitFormatted)"
        return (
            amount,
            dialog,
            BudgetStatusSnippetView(
                headlineAmount: formatted,
                statusTitle: isOver ? "Over budget" : "Remaining budget",
                caption: caption,
                progress: progress,
                isOverBudget: isOver,
                hasBudget: true
            )
        )
        #else
        let snapshot = WidgetDataManager.shared.loadSnapshot()
        guard snapshot.budgetTotal > 0 else {
            return (
                0,
                "You haven’t set a budget in Spendy yet.",
                BudgetStatusSnippetView(
                    headlineAmount: "No Budget",
                    statusTitle: "Budget",
                    caption: "Set a monthly or cycle budget in Spendy to track your pace.",
                    progress: 0,
                    isOverBudget: false,
                    hasBudget: false
                )
            )
        }
        let isOver = snapshot.budgetOverage > 0
        let amount = isOver ? snapshot.budgetOverage : snapshot.remainingBudget
        let formatted = formatAmount(amount, symbol: snapshot.currencySymbol)
        let limitFormatted = formatAmount(snapshot.budgetTotal, symbol: snapshot.currencySymbol)
        let dialog = isOver
            ? "You are \(formatted) over budget."
            : "You have \(formatted) left for this budget cycle, with \(snapshot.daysLeft) days remaining."
        let caption = isOver
            ? "Over your \(limitFormatted) limit · \(snapshot.daysLeft) days left"
            : "\(snapshot.pacingCaption) · \(snapshot.daysLeft) days left of \(limitFormatted)"
        return (
            amount,
            dialog,
            BudgetStatusSnippetView(
                headlineAmount: formatted,
                statusTitle: isOver ? "Over budget" : "Remaining budget",
                caption: caption,
                progress: snapshot.budgetProgress,
                isOverBudget: isOver,
                hasBudget: true
            )
        )
        #endif
    }

    @MainActor
    static func subscriptionsSummary(matching subscription: SubscriptionAppEntity? = nil) -> (count: Int, dialog: String, view: SubscriptionsSnippetView) {
        let symbol = currentCurrencySymbol()
        #if !WIDGET_EXTENSION
        let active: [WidgetSubscriptionRecord] = ExpenseStore.shared.subscriptions
            .filter { !$0.isCancelled && !$0.isPaused }
            .sorted { $0.nextBillingDate < $1.nextBillingDate }
            .map {
                WidgetSubscriptionRecord(
                    id: $0.id.uuidString,
                    name: $0.name,
                    amount: $0.amount,
                    cycle: $0.cycle.rawValue,
                    renewalDate: $0.nextBillingDate,
                    sfSymbol: $0.sfSymbol,
                    colorHex: $0.colorHex,
                    isTrial: $0.isTrial,
                    isPaused: $0.isPaused,
                    isCancelled: $0.isCancelled
                )
            }
        #else
        let stored = WidgetDataManager.shared.loadSubscriptions()
        let active = stored.filter { !$0.isCancelled && !$0.isPaused }
            .sorted { $0.renewalDate < $1.renewalDate }
        #endif

        if let subscription {
            let formatted = formatAmount(subscription.amount, symbol: symbol)
            let due = dueDescription(for: subscription.renewalDate, isTrial: subscription.isTrial, isPaused: subscription.isPaused, isCancelled: subscription.isCancelled)
            let row = SnippetSubscriptionRowItem(
                id: subscription.id,
                name: subscription.name,
                symbol: subscription.sfSymbol,
                amountText: formatted,
                dueText: "\(subscription.cycle) · \(due)"
            )
            return (
                1,
                "\(subscription.name) is \(formatted) (\(subscription.cycle.lowercased())), \(due).",
                SubscriptionsSnippetView(
                    title: subscription.name,
                    monthlyTotalText: formatted,
                    subtitle: "\(subscription.cycle) · \(due)",
                    items: [row]
                )
            )
        }

        let fallbackItems = WidgetDataManager.shared.loadSnapshot().subscriptions
        let rows: [SnippetSubscriptionRowItem] = active.isEmpty
            ? fallbackItems.map { item in
                SnippetSubscriptionRowItem(
                    id: item.id,
                    name: item.name,
                    symbol: item.sfSymbol,
                    amountText: formatAmount(item.amount, symbol: symbol),
                    dueText: dueDescription(for: item.renewalDate, isTrial: item.isTrial, isPaused: false, isCancelled: false)
                )
            }
            : active.map { item in
                SnippetSubscriptionRowItem(
                    id: item.id,
                    name: item.name,
                    symbol: item.sfSymbol,
                    amountText: formatAmount(item.amount, symbol: symbol),
                    dueText: dueDescription(for: item.renewalDate, isTrial: item.isTrial, isPaused: item.isPaused, isCancelled: item.isCancelled)
                )
            }

        let monthlyTotal: Double = active.reduce(0) { sum, sub in
            if sub.isTrial { return sum }
            switch sub.cycle.lowercased() {
            case "yearly": return sum + (sub.amount / 12.0)
            case "weekly": return sum + (sub.amount * 4.33)
            default: return sum + sub.amount
            }
        }
        let totalFormatted = formatAmount(monthlyTotal, symbol: symbol)
        let count = rows.count
        let dialog: String
        if let next = rows.first {
            dialog = count == 1
                ? "You have 1 active subscription: \(next.name) (\(next.amountText)), \(next.dueText)."
                : "You have \(count) active subscriptions totaling \(totalFormatted) a month. Next up: \(next.name) (\(next.amountText)), \(next.dueText)."
        } else {
            dialog = "You have no active subscriptions recorded in Spendy."
        }
        return (
            count,
            dialog,
            SubscriptionsSnippetView(
                title: "Subscriptions",
                monthlyTotalText: "\(totalFormatted)/mo",
                subtitle: count == 0 ? "No active recurring bills." : "\(count) active \(count == 1 ? "subscription" : "subscriptions")",
                items: rows
            )
        )
    }
}

// MARK: - Core App Intents

struct LogTransactionIntent: AppIntent {
    static var title: LocalizedStringResource = "Log Transaction"
    static var description = IntentDescription(
        "Log an expense or income in Spendy, optionally specifying account, note, and date.",
        categoryName: "Transactions"
    )
    static var authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    static var isDiscoverable = true

    static var supportedModes: IntentModes {
        .foreground(.dynamic)
    }

    @Parameter(
        title: "Type",
        requestValueDialog: IntentDialog("Expense or income?")
    )
    var type: TransactionTypeAppEnum?

    @Parameter(
        title: "Category",
        requestValueDialog: IntentDialog("Category")
    )
    var category: CategoryAppEntity?

    @Parameter(
        title: "Amount",
        requestValueDialog: IntentDialog("Amount")
    )
    var amount: Double?

    @Parameter(title: "Account")
    var account: AccountAppEntity?

    @Parameter(title: "Note")
    var note: String?

    @Parameter(title: "Date")
    var date: Date?

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$type) for \(\.$category)") {
            \.$amount
            \.$account
            \.$note
            \.$date
        }
    }

    init() {}

    init(
        type: TransactionTypeAppEnum?,
        category: CategoryAppEntity? = nil,
        amount: Double? = nil,
        account: AccountAppEntity? = nil,
        note: String? = nil,
        date: Date? = nil
    ) {
        self.type = type
        self.category = category
        self.amount = amount
        self.account = account
        self.note = note
        self.date = date
    }

    @MainActor
    func perform() async throws -> some ProvidesDialog & ShowsSnippetView {
        let resolvedType: TransactionTypeAppEnum
        if let type {
            resolvedType = type
        } else {
            resolvedType = try await $type.requestValue(IntentDialog("Expense or income?"))
        }

        let resolvedCategory = try await resolveCategory(for: resolvedType)
        let resolvedAmount = try await resolveAmount()
        let result = try SpendyIntentLogic.saveTransaction(
            kind: resolvedType == .income ? .income : .expense,
            amount: resolvedAmount,
            title: nil,
            category: resolvedCategory,
            account: account,
            destinationAccount: nil,
            date: date ?? Date(),
            note: note
        )
        return .result(dialog: IntentDialog(stringLiteral: result.dialog), view: result.snippet)
    }

    private func resolveAmount() async throws -> Double {
        if let amount, amount > 0, amount.isFinite {
            return abs(amount)
        }
        let entered = try await $amount.requestValue(IntentDialog("Amount"))
        guard entered > 0, entered.isFinite else { throw SpendyIntentError.invalidAmount }
        return abs(entered)
    }

    private func resolveCategory(for type: TransactionTypeAppEnum) async throws -> CategoryAppEntity {
        if let category {
            return category
        }
        let options = try await CategoryAppEntityQuery().suggestedEntities()
            .filter { type == .income ? !$0.isExpense : $0.isExpense }
        if options.count == 1 {
            return options[0]
        }
        if options.isEmpty {
            return try await $category.requestValue(IntentDialog("Category"))
        }
        return try await $category.requestDisambiguation(
            among: Array(options.prefix(16)),
            dialog: IntentDialog("Category")
        )
    }
}

nonisolated struct QuickAddExpenseIntent: AppIntent {
    static var title: LocalizedStringResource = "Quick Add"
    static var description = IntentDescription(
        "Open Spendy’s keypad to log a transaction.",
        categoryName: "Transactions"
    )
    static var authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    static var isDiscoverable = true

    static var supportedModes: IntentModes {
        .foreground(.immediate)
    }

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        WidgetDataManager.shared.setPendingQuickAdd()
        #if !WIDGET_EXTENSION
        QuickActionManager.shared.presentQuickAddFromIntent()
        #endif
        return .result()
    }
}

nonisolated struct OpenReceiptScannerIntent: AppIntent {
    static var title: LocalizedStringResource = "Scan Receipt"
    static var description = IntentDescription("Open Spendy’s receipt camera.", categoryName: "Transactions")
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static var isDiscoverable = true

    static var supportedModes: IntentModes { .foreground(.immediate) }

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        QuickActionManager.shared.presentReceiptScan()
        #endif
        return .result()
    }
}

struct SpendingSummaryIntent: AppIntent {
    static var title: LocalizedStringResource = "Check Spending"
    static var description = IntentDescription("Find out how much you spent today, in the last seven days, or this month.", categoryName: "Insights")
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static var isDiscoverable = true
    static var supportedModes: IntentModes { .background }

    @Parameter(title: "Period", default: .today)
    var period: SpendingPeriodAppEnum

    static var parameterSummary: some ParameterSummary {
        Summary("Check spending for \(\.$period)")
    }

    init() { period = .today }
    init(period: SpendingPeriodAppEnum) { self.period = period }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Double> & ProvidesDialog & ShowsSnippetView {
        let summary = SpendyIntentLogic.spendingSummary(period: period)
        return .result(
            value: summary.amount,
            dialog: IntentDialog(stringLiteral: summary.dialog),
            view: summary.view
        )
    }
}

nonisolated struct BudgetStatusIntent: AppIntent {
    static var title: LocalizedStringResource = "Check Budget Room"
    static var description = IntentDescription("Find out what remains in your current budget cycle.", categoryName: "Insights")
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static var isDiscoverable = true
    static var supportedModes: IntentModes { .background }

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Double> & ProvidesDialog & ShowsSnippetView {
        let status = SpendyIntentLogic.budgetStatus()
        return .result(
            value: status.amount,
            dialog: IntentDialog(stringLiteral: status.dialog),
            view: status.view
        )
    }
}

struct CategorySpendingIntent: AppIntent {
    static var title: LocalizedStringResource = "Check Category Spending"
    static var description = IntentDescription("Find this month’s spending in a category.", categoryName: "Insights")
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static var isDiscoverable = true
    static var supportedModes: IntentModes { .background }

    @Parameter(title: "Category", requestValueDialog: IntentDialog("Which category?"))
    var category: CategoryAppEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Check spending in \(\.$category)")
    }

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Double> & ProvidesDialog & ShowsSnippetView {
        let summary = SpendyIntentLogic.spendingSummary(period: .month, category: category)
        return .result(
            value: summary.amount,
            dialog: IntentDialog(stringLiteral: summary.dialog),
            view: summary.view
        )
    }
}

nonisolated struct UpcomingSubscriptionsIntent: AppIntent {
    static var title: LocalizedStringResource = "Check Upcoming Bills"
    static var description = IntentDescription("See active subscriptions and upcoming renewal dates.", categoryName: "Insights")
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static var isDiscoverable = true
    static var supportedModes: IntentModes { .background }

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog & ShowsSnippetView {
        let summary = SpendyIntentLogic.subscriptionsSummary()
        return .result(
            value: summary.count,
            dialog: IntentDialog(stringLiteral: summary.dialog),
            view: summary.view
        )
    }
}

// MARK: - App Shortcuts Provider (Max 10)

#if !WIDGET_EXTENSION
nonisolated struct SpendyShortcutsProvider: AppShortcutsProvider {
    static var shortcutTileColor: ShortcutTileColor { .blue }

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogTransactionIntent(type: .expense),
            phrases: [
                "Add expense in \(.applicationName)",
                "Log expense in \(.applicationName)",
                "Record expense in \(.applicationName)"
            ],
            shortTitle: "Add Expense",
            systemImageName: "arrow.up.right"
        )

        AppShortcut(
            intent: LogTransactionIntent(type: .income),
            phrases: [
                "Add income in \(.applicationName)",
                "Log income in \(.applicationName)"
            ],
            shortTitle: "Add Income",
            systemImageName: "arrow.down.left"
        )

        AppShortcut(
            intent: LogTransactionIntent(),
            phrases: [
                "Log transaction in \(.applicationName)"
            ],
            shortTitle: "Log Transaction",
            systemImageName: "plus.circle.fill"
        )

        AppShortcut(
            intent: QuickAddExpenseIntent(),
            phrases: [
                "Quick add in \(.applicationName)",
                "Open keypad in \(.applicationName)"
            ],
            shortTitle: "Quick Add",
            systemImageName: "plus"
        )

        AppShortcut(
            intent: OpenReceiptScannerIntent(),
            phrases: ["Scan a receipt in \(.applicationName)"],
            shortTitle: "Scan Receipt",
            systemImageName: "camera.viewfinder"
        )

        AppShortcut(
            intent: SpendingSummaryIntent(period: .today),
            phrases: ["How much did I spend today in \(.applicationName)"],
            shortTitle: "Today’s Spending",
            systemImageName: "chart.bar"
        )

        AppShortcut(
            intent: SpendingSummaryIntent(period: .month),
            phrases: ["How much did I spend this month in \(.applicationName)"],
            shortTitle: "Monthly Spending",
            systemImageName: "calendar"
        )

        AppShortcut(
            intent: CategorySpendingIntent(),
            phrases: [
                "How much did I spend on \(\.$category) in \(.applicationName)",
                "Check \(\.$category) spending in \(.applicationName)"
            ],
            shortTitle: "Category Spending",
            systemImageName: "square.grid.2x2"
        )

        AppShortcut(
            intent: BudgetStatusIntent(),
            phrases: ["How much budget is left in \(.applicationName)"],
            shortTitle: "Budget Room",
            systemImageName: "circle.dotted"
        )

        AppShortcut(
            intent: UpcomingSubscriptionsIntent(),
            phrases: [
                "Check upcoming bills in \(.applicationName)",
                "Check subscriptions in \(.applicationName)"
            ],
            shortTitle: "Upcoming Bills",
            systemImageName: "arrow.triangle.2.circlepath"
        )
    }
}
#endif

// MARK: - Widget Configuration

nonisolated enum SpendyWidgetFocus: String, AppEnum, Sendable {
    case today = "Today"
    case budget = "Budget"
    case week = "This Week"
    case category = "Category"

    static var typeDisplayRepresentation = TypeDisplayRepresentation("Show")

    static var caseDisplayRepresentations: [SpendyWidgetFocus: DisplayRepresentation] = [
        .today: DisplayRepresentation(title: "Today", image: .init(systemName: "sun.max")),
        .budget: DisplayRepresentation(title: "Budget", image: .init(systemName: "circle.dotted")),
        .week: DisplayRepresentation(title: "This Week", image: .init(systemName: "chart.bar")),
        .category: DisplayRepresentation(title: "Category", image: .init(systemName: "square.grid.2x2"))
    ]
}

struct SpendyHomeWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Spendy Widget"
    static var description = IntentDescription("Choose Today, Budget, This Week, or a category.")
    static var isDiscoverable = false

    @Parameter(title: "Show", default: .today)
    var focus: SpendyWidgetFocus

    @Parameter(title: "Category")
    var category: CategoryAppEntity?

    init() {
        self.focus = .today
    }

    init(focus: SpendyWidgetFocus, category: CategoryAppEntity? = nil) {
        self.focus = focus
        self.category = category
    }

    static var parameterSummary: some ParameterSummary {
        When(\.$focus, .equalTo, .category) {
            Summary("Show \(\.$focus): \(\.$category)")
        } otherwise: {
            Summary("Show \(\.$focus)")
        }
    }
}
