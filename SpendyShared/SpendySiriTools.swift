//
//  SpendySiriTools.swift
//  Spendy
//
//  iOS 27+ Siri AI tool intents, generable transaction draft, and in-app search.
//

import AppIntents
import SwiftUI

// MARK: - iOS 27.3 Siri AI Tools

@available(iOS 27.3, *)
@AppIntent(.tool)
struct SiriLogTransactionTool: AppIntent {
    static var title: LocalizedStringResource = "Record Transaction"
    static var description = IntentDescription(
        "Log an expense, income, or account transfer from natural speech with optional merchant title, category, account, date, and note.",
        categoryName: "Transactions"
    )
    static var authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed
    static var isDiscoverable = true
    static var supportedModes: IntentModes { .foreground(.dynamic) }

    @Parameter(title: "Transaction Type", default: .expense)
    var kind: TransactionKindAppEnum

    @Parameter(title: "Amount", requestValueDialog: IntentDialog("How much?"))
    var amount: Double?

    @Parameter(title: "Title or Merchant")
    var title: String?

    @Parameter(title: "Category")
    var category: CategoryAppEntity?

    @Parameter(title: "Account")
    var account: AccountAppEntity?

    @Parameter(title: "Destination Account")
    var destinationAccount: AccountAppEntity?

    @Parameter(title: "Date")
    var date: Date?

    @Parameter(title: "Note")
    var note: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Record \(\.$kind) of \(\.$amount)") {
            \.$title
            \.$category
            \.$account
            \.$destinationAccount
            \.$date
            \.$note
        }
    }

    init() {
        self.kind = .expense
    }

    @MainActor
    func perform() async throws -> some ProvidesDialog & ShowsSnippetView {
        let resolvedAmount: Double
        if let amount, amount > 0, amount.isFinite {
            resolvedAmount = abs(amount)
        } else {
            let entered = try await $amount.requestValue(IntentDialog("How much?"))
            guard entered > 0, entered.isFinite else { throw SpendyIntentError.invalidAmount }
            resolvedAmount = abs(entered)
        }

        let resolvedCategory: CategoryAppEntity?
        if kind == .transfer {
            resolvedCategory = nil
        } else if let category {
            resolvedCategory = category
        } else {
            let isIncome = kind == .income
            let candidates = try await CategoryAppEntityQuery().suggestedEntities()
                .filter { $0.isExpense != isIncome }
            let searchText = [title, note].compactMap { $0 }.joined(separator: " ")
            #if !WIDGET_EXTENSION
            let matcherId: String? = {
                guard !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                let storeCategories = ExpenseStore.shared.categories
                    .filter { ($0.type == .income) == isIncome && !$0.isHidden }
                    .map { ReceiptCategoryMatcher.Option(id: $0.id, label: $0.label) }
                return ReceiptCategoryMatcher.categoryID(
                    merchant: title ?? searchText,
                    receiptText: note ?? searchText,
                    categories: storeCategories
                )
            }()
            #else
            let matcherId: String? = nil
            #endif
            if let matcherId, let matched = candidates.first(where: { $0.id == matcherId }) {
                resolvedCategory = matched
            } else {
                let lowered = searchText.lowercased()
                if !lowered.isEmpty,
                   let inferred = candidates.first(where: {
                       lowered.contains($0.name.lowercased()) || $0.name.lowercased().contains(lowered)
                   }) {
                    resolvedCategory = inferred
                } else if candidates.count == 1 {
                    resolvedCategory = candidates[0]
                } else if candidates.isEmpty {
                    resolvedCategory = nil
                } else {
                    resolvedCategory = try await $category.requestDisambiguation(
                        among: Array(candidates.prefix(16)),
                        dialog: IntentDialog("Which category?")
                    )
                }
            }
        }

        let resolvedDestination: AccountAppEntity?
        if kind == .transfer {
            if let destinationAccount {
                resolvedDestination = destinationAccount
            } else {
                let accounts = try await AccountAppEntityQuery().suggestedEntities()
                let sourceId = account?.id ?? SpendyIntentLogic.resolveDefaultAccount()?.id
                let choices = accounts.filter { $0.id != sourceId }
                if choices.count == 1 {
                    resolvedDestination = choices[0]
                } else {
                    resolvedDestination = try await $destinationAccount.requestDisambiguation(
                        among: Array(choices.prefix(12)),
                        dialog: IntentDialog("Transfer to which account?")
                    )
                }
            }
        } else {
            resolvedDestination = nil
        }

        let result = try SpendyIntentLogic.saveTransaction(
            kind: kind,
            amount: resolvedAmount,
            title: title,
            category: resolvedCategory,
            account: account,
            destinationAccount: resolvedDestination,
            date: date ?? Date(),
            note: note
        )
        return .result(dialog: IntentDialog(stringLiteral: result.dialog), view: result.snippet)
    }
}

@available(iOS 27.3, *)
@AppIntent(.tool)
struct SiriQuerySpendingTool: AppIntent {
    static var title: LocalizedStringResource = "Query Spending or Income"
    static var description = IntentDescription(
        "Answer questions about spending or income for today, last 7 days, this month, or custom dates, optionally filtered by category or account.",
        categoryName: "Insights"
    )
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static var isDiscoverable = true
    static var supportedModes: IntentModes { .background }

    @Parameter(title: "Period", default: .month)
    var period: SpendingPeriodAppEnum

    @Parameter(title: "Type", default: .expense)
    var type: TransactionTypeAppEnum

    @Parameter(title: "Start Date")
    var startDate: Date?

    @Parameter(title: "End Date")
    var endDate: Date?

    @Parameter(title: "Category")
    var category: CategoryAppEntity?

    @Parameter(title: "Account")
    var account: AccountAppEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("Check \(\.$type) for \(\.$period)") {
            \.$category
            \.$account
            \.$startDate
            \.$endDate
        }
    }

    init() {
        self.period = .month
        self.type = .expense
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Double> & ProvidesDialog & ShowsSnippetView {
        let summary = SpendyIntentLogic.spendingSummary(
            period: period,
            startDate: startDate,
            endDate: endDate,
            category: category,
            account: account,
            type: type
        )
        return .result(
            value: summary.amount,
            dialog: IntentDialog(stringLiteral: summary.dialog),
            view: summary.view
        )
    }
}

@available(iOS 27.3, *)
@AppIntent(.tool)
struct SiriQueryBudgetTool: AppIntent {
    static var title: LocalizedStringResource = "Query Budget Status"
    static var description = IntentDescription(
        "Check remaining budget, overage, daily safe spending pace, and days left in the cycle.",
        categoryName: "Insights"
    )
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

@available(iOS 27.3, *)
@AppIntent(.tool)
struct SiriQuerySubscriptionsTool: AppIntent {
    static var title: LocalizedStringResource = "Query Subscriptions"
    static var description = IntentDescription(
        "Check recurring subscriptions, monthly subscription total, and upcoming due dates.",
        categoryName: "Insights"
    )
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static var isDiscoverable = true
    static var supportedModes: IntentModes { .background }

    @Parameter(title: "Subscription")
    var subscription: SubscriptionAppEntity?

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog & ShowsSnippetView {
        let summary = SpendyIntentLogic.subscriptionsSummary(matching: subscription)
        return .result(
            value: summary.count,
            dialog: IntentDialog(stringLiteral: summary.dialog),
            view: summary.view
        )
    }
}

// MARK: - iOS 27.0 In-App Search Intent

@available(iOS 27.0, *)
@AppIntent(schema: .system.searchInApp)
struct SearchSpendyIntent {
    static var title: LocalizedStringResource = "Search Transactions"
    static var searchScopes: [StringSearchScope] = [.general]
    static var supportedModes: IntentModes { .foreground(.immediate) }

    @Parameter
    var criteria: StringSearchCriteria

    init() {
        self.criteria = StringSearchCriteria(term: "")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        QuickActionManager.shared.targetTab = .home
        QuickActionManager.shared.requestedSearchQuery = criteria.term
        #endif
        return .result()
    }
}
