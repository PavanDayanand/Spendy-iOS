//
//  AllTransactionsView.swift
//  Spendy
//
//  Clean Full-Screen Transactions View:
//  - Native navigation bar with Back, title, and filter visibility action
//  - Pinned content filters below the system toolbar
//  - Individual Transaction Cards with SpendyIconBadge, Title, Mini Bank Indicator & Formatted Amount
//  - System search and Add Transaction action in the bottom toolbar
//

import SwiftUI

private struct CompactTransactionSearch: ViewModifier {
    let enabled: Bool
    @Binding var query: String
    @Binding var isPresented: Bool

    func body(content: Content) -> some View {
        if enabled {
            content.searchable(text: $query, isPresented: $isPresented, prompt: "Search transactions")
        } else {
            content
        }
    }
}

struct AllTransactionsView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(ExpenseStore.self) private var store
    
    @State var areFiltersExpanded: Bool = true
    
    // Optional chart scope stays applied even when the browser filters change.
    var spendingScope: SpendingScope? = nil
    var scopeStart: Date? = nil
    var scopeEnd: Date? = nil
    var scopeAccountID: String? = nil
    var scopeTitle: String? = nil
    var initialSearchQuery: String = ""

    // Search & Filters
    @State private var pinnedHeaderHeight: CGFloat = 116
    @State private var searchQuery: String = ""
    @State private var usesWideControls = false
    @State private var selectedCategoryIDs: Set<String>? = nil
    @State private var showsCategoryFilter = false
    @State private var showsAccountFilter = false
    @State private var selectedAccountId: String? = nil
    @State private var selectedTransactionType: TransactionType? = nil
    @State private var isSearchPresented = false
    
    // Sheets
    @State private var pendingTransactionEdit: Transaction? = nil
    @State private var inspectingTransaction: Transaction? = nil
    @State private var editingTransaction: Transaction? = nil
    @State private var showAddTransaction: Bool = false
    @State private var isUncategorizedExpanded: Bool = false
    
    // MARK: - Filtered Transactions
    private var filteredTransactions: [Transaction] {
        var txs = store.transactions.filter { spendingScope?.contains($0) ?? true }
        if let scopeStart, let scopeEnd {
            txs = txs.filter { $0.type == .expense && $0.date >= scopeStart && $0.date < scopeEnd && $0.date <= (spendingScope?.referenceDate ?? Date()) && $0.amount.isFinite && $0.amount >= 0 }
        }
        if let scopeAccountID, scopeAccountID != "all" {
            txs = txs.filter { $0.accountId == scopeAccountID }
        }
        
        // 1. Type Filter
        if let type = selectedTransactionType {
            txs = txs.filter { $0.type == type }
        }
        
        // 2. Category Filter
        if let selectedCategoryIDs {
            txs = txs.filter { $0.type != .transfer && selectedCategoryIDs.contains($0.categoryId) }
        }
        
        // 3. Account Filter
        if let accId = selectedAccountId {
            txs = txs.filter { $0.accountId == accId || $0.toAccountId == accId }
        }
        
        // 4. Search Query
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !query.isEmpty {
            txs = txs.filter { tx in
                let cat = store.displayCategory(for: tx)
                let acc = store.account(for: tx.accountId)
                return store.displayTitle(for: tx).lowercased().contains(query) ||
                       (tx.notes?.lowercased().contains(query) ?? false) ||
                       cat.label.lowercased().contains(query) ||
                       acc.label.lowercased().contains(query)
            }
        }
        
        return txs.sorted(by: { $0.date > $1.date })
    }
    
    private var uncategorizedTransactions: [Transaction] {
        guard selectedCategoryIDs == nil, spendingScope == nil else { return [] }
        return filteredTransactions.filter { store.isUncategorized($0) }
    }

    // MARK: - Date Grouped Tuples: (DateTitle, GroupNetTotal, [Transaction])
    private var groupedTransactions: [(String, Double, [Transaction])] {
        let calendar = Calendar.current
        var groups: [String: [Transaction]] = [:]
        var order: [String] = []
        let uncategorizedIDs = Set(uncategorizedTransactions.map(\.id))
        
        for tx in filteredTransactions where !uncategorizedIDs.contains(tx.id) {
            let key: String
            if calendar.isDateInToday(tx.date) {
                key = "Today"
            } else if calendar.isDateInYesterday(tx.date) {
                key = "Yesterday"
            } else {
                key = SpendyDateFormatterCache.dayMonth.string(from: tx.date)
            }
            
            if groups[key] == nil {
                order.append(key)
            }
            groups[key, default: []].append(tx)
        }
        
        return order.map { key in
            let txs = groups[key] ?? []
            let netTotal = txs.reduce(0.0) { sum, tx in
                switch tx.type {
                case .expense: return sum - tx.amount
                case .income: return sum + tx.amount
                case .transfer: return sum
                }
            }
            return (key, netTotal, txs)
        }
    }
    
    // MARK: - Labels
    private var categoryFilterItems: [AnalyticsBreakdownItem] {
        store.categories.filter { (spendingScope?.categoryIDs?.contains($0.id) ?? true) && (scopeStart == nil || $0.type == .expense) }.map {
            AnalyticsBreakdownItem(id: $0.id, label: $0.label, sfSymbol: $0.sfSymbol,
                colorHex: $0.colorHex, txCount: 0, amount: 0, percentage: 0)
        }
    }

    private var categoryButtonLabel: String {
        if let selectedCategoryIDs {
            if selectedCategoryIDs.count == 1, let id = selectedCategoryIDs.first { return store.category(for: id).label }
            return "Categories · \(selectedCategoryIDs.count)"
        }
        if let ids = spendingScope?.categoryIDs { return "Categories · \(ids.count)" }
        return "Categories"
    }

    private var accountButtonLabel: String {
        if let accId = selectedAccountId, let acc = store.accounts.first(where: { $0.id == accId }) {
            return acc.label
        }
        if let ids = spendingScope?.accountIDs {
            if ids.count == 1, let id = ids.first { return store.account(for: id).label }
            return "Accounts · \(ids.count)"
        }
        return "Accounts"
    }
    
    private var typeButtonLabel: String {
        if scopeStart != nil || spendingScope != nil { return "Expenses" }
        switch selectedTransactionType {
        case .expense: return "Expenses"
        case .income: return "Income"
        case .transfer: return "Transfers"
        case .none: return "All Types"
        }
    }
    
    private var pinnedHeader: some View {
        VStack(spacing: 0) {
            if let scopeStart, let scopeEnd {
                VStack(spacing: 3) {
                    Text("Expenses · \(spendingScope?.accountIDs != nil ? accountButtonLabel : (store.accounts.first { $0.id == scopeAccountID }?.label ?? "All accounts"))")
                    if let ids = spendingScope?.categoryIDs { Text("\(ids.count) selected categories") }
                    Text(scopeStart.formatted(.dateTime.day().month(.abbreviated).year()) + " – " + scopeEnd.addingTimeInterval(-0.000001).formatted(.dateTime.day().month(.abbreviated).year()))
                }
                .font(.caption).foregroundStyle(SpendyColors.textSecondary)
                .padding(.vertical, 6)
            }

            // Horizontal Scrollable Liquid Glass Filter Capsules
            if areFiltersExpanded && !usesWideControls {
                horizontalFilterBar
                    .padding(.vertical, 8)
                    .transition(.opacity)
                    .accessibilityIdentifier("transaction-filters")
            }
        }
        .animation(reduceMotion ? nil : AppMotion.fluidSpring, value: areFiltersExpanded)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { pinnedHeaderHeight = $0 }

    }

    // MARK: - Body
    var body: some View {
        GeometryReader { viewport in
            ZStack {
                // Clean Background
                SpendyColors.appBackground
                    .ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        // Grouped Transactions List
                        if filteredTransactions.isEmpty {
                            emptyStateView
                                .frame(minHeight: max(0, viewport.size.height - pinnedHeaderHeight - 24))
                                .frame(maxWidth: .infinity)
                        } else {
                            LazyVStack(spacing: 20) {
                                if !uncategorizedTransactions.isEmpty {
                                    UncategorizedStackSection(
                                        transactions: uncategorizedTransactions,
                                        isExpanded: $isUncategorizedExpanded,
                                        onInspect: { tx in
                                            inspectingTransaction = tx
                                        }
                                    )
                                }

                                ForEach(groupedTransactions, id: \.0) { groupTitle, groupNet, txs in
                                    VStack(alignment: .leading, spacing: 10) {
                                        // Section Header: Date (Left) & Group Total (Right)
                                        HStack {
                                            Text(groupTitle)
                                                .font(AppTypography.subheadlineSemibold)
                                                .foregroundStyle(SpendyColors.textSecondary)

                                            Spacer()

                                            Text(formattedGroupNetTotal(groupNet))
                                                .spendyNumberFont(size: 14, weight: .medium, tracking: -0.2)
                                                .foregroundStyle(SpendyColors.textTertiary)
                                        }
                                        .padding(.horizontal, 4)

                                        // Individual Transaction Cards (Matching Category Card Design)
                                        SpendyGroupedList(items: txs, isEnclosed: !usesWideControls) { tx in
                                            transactionCard(tx)
                                                .accessibilityIdentifier("spending-transaction-\(tx.id)")
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.top, 2)
                            .padding(.bottom, 16)
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .safeAreaBar(edge: .top, spacing: 0) { pinnedHeader }
                .scrollEdgeEffectStyle(.soft, for: .top)
                .accessibilityIdentifier("allTransactionsViewport")
            }
        }
        .onGeometryChange(for: Bool.self) {
            $0.size.width >= 600 && $0.size.height >= 430
        } action: { usesWideControls = $0 }
        .safeAreaInset(edge: .bottom, alignment: .trailing, spacing: 0) {
            if usesWideControls {
                VStack(spacing: 8) {
                if areFiltersExpanded {
                    horizontalFilterBar
                        .accessibilityIdentifier("transaction-filters")
                }
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .accessibilityHidden(true)
                    TextField("Search transactions", text: $searchQuery)
                    Button(areFiltersExpanded ? "Hide filters" : "Filters",
                           systemImage: "line.3.horizontal.decrease") {
                        areFiltersExpanded.toggle()
                    }
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityIdentifier("home-transactions-filters")
                Button { showAddTransaction = true } label: {
                    Label("Add", systemImage: "plus")
                        .font(.headline)
                        .padding(.horizontal, 20)
                        .frame(minHeight: 48)
                        .foregroundStyle(SpendyColors.inverseText)
                        .background(SpendyColors.textPrimary, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add Transaction")
                .accessibilityIdentifier("transactions-add")
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                }
                .background(SpendyColors.appBackground)
            }
        }
        .navigationTitle(scopeTitle ?? "All Transactions")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(.visible, for: .navigationBar)
        .onAppear {
            let trimmed = initialSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty, searchQuery.isEmpty {
                searchQuery = trimmed
                isSearchPresented = true
            }
        }
        .modifier(CompactTransactionSearch(enabled: !usesWideControls, query: $searchQuery, isPresented: $isSearchPresented))
        .searchPresentationToolbarBehavior(.avoidHidingContent)
        .toolbar {
            if !usesWideControls {
            ToolbarItem(placement: .topBarTrailing) {
                Button(areFiltersExpanded ? "Hide transaction filters" : "Show transaction filters",
                       systemImage: areFiltersExpanded ? "xmark" : "line.3.horizontal.decrease") {
                    areFiltersExpanded.toggle()
                }
                .accessibilityIdentifier("home-transactions-filters")
            }
            }
            if !usesWideControls {
                DefaultToolbarItem(kind: .search, placement: .bottomBar)
                ToolbarSpacer(.flexible, placement: .bottomBar)
                ToolbarItem(placement: .bottomBar) {
                    Button("Add Transaction", systemImage: "plus") { showAddTransaction = true }
                        .accessibilityIdentifier("transactions-add")
                }
            }
        }
        .toolbarVisibility(.hidden, for: .tabBar)
        .fullScreenCover(isPresented: $showAddTransaction) {
            AddTransactionView()
        }
        .fullScreenCover(item: $editingTransaction) { tx in
            AddTransactionView(transactionToEdit: tx)
        }
        .sheet(isPresented: $showsCategoryFilter) {
            SpendingBreakdownFilter(items: categoryFilterItems, byCategory: true, selectedIDs: $selectedCategoryIDs)
        }
        .sheet(isPresented: $showsAccountFilter) {
            ReceiptAccountPicker(selectedAccountId: Binding(
                get: { selectedAccountId ?? "all" },
                set: { selectedAccountId = $0 == "all" ? nil : $0 }
            ), title: "Accounts",
                accounts: store.accounts.filter { spendingScope?.accountIDs?.contains($0.id)
                    ?? (scopeAccountID == nil || scopeAccountID == "all" || scopeAccountID == $0.id) },
                currencySymbol: store.currencySymbol, showsAllAccounts: true)
        }
        .sheet(item: $inspectingTransaction, onDismiss: {
            editingTransaction = pendingTransactionEdit
            pendingTransactionEdit = nil
        }) { tx in
            TransactionDetailSheet(transaction: tx) { txToEdit in
                pendingTransactionEdit = txToEdit
                inspectingTransaction = nil
            }
        }
    }

    // MARK: - 2. Horizontal Scrollable Liquid Glass Filter Capsules (On Top Layer)
    private var horizontalFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                // Shared searchable, multi-select category picker.
                Group {
                    let isCatSelected = selectedCategoryIDs != nil || spendingScope?.categoryIDs != nil
                    SpendyFilterControl(title: categoryButtonLabel, systemImage: "circle.grid.2x2",
                        isSelected: isCatSelected,
                        selectedSymbol: (selectedCategoryIDs ?? spendingScope?.categoryIDs)?.first.map { store.category(for: $0).sfSymbol },
                        selectionCount: (selectedCategoryIDs ?? spendingScope?.categoryIDs)?.count ?? 0,
                        size: .small,
                        onOpen: { showsCategoryFilter = true },
                        onClear: selectedCategoryIDs != nil && spendingScope?.categoryIDs == nil ? { selectedCategoryIDs = nil } : nil,
                        controlIdentifier: "transactions-filter-category")
                }
                .buttonStyle(.plain)
                
                // Match the category control with the existing account picker drawer.
                Group {
                    let isAccSelected = selectedAccountId != nil || spendingScope?.accountIDs != nil
                        || (scopeAccountID != nil && scopeAccountID != "all")
                    SpendyFilterControl(title: accountButtonLabel, systemImage: "building.columns",
                        isSelected: isAccSelected,
                        selectedSymbol: selectedAccountId.map { store.account(for: $0).sfSymbol }
                            ?? spendingScope?.accountIDs?.first.map { store.account(for: $0).sfSymbol }
                            ?? scopeAccountID.map { store.account(for: $0).sfSymbol },
                        selectionCount: selectedAccountId != nil ? 1 : spendingScope?.accountIDs?.count ?? 1,
                        size: .small,
                        onOpen: { showsAccountFilter = true },
                        onClear: selectedAccountId != nil && spendingScope?.accountIDs == nil && (scopeAccountID == nil || scopeAccountID == "all") ? { selectedAccountId = nil } : nil,
                        controlIdentifier: "transactions-filter-account")
                }
                .buttonStyle(.plain)
                
                // 3. [Type] Liquid Glass Menu (Expenses, Income, Transfers)
                Menu {
                    Picker("Transaction Type", selection: $selectedTransactionType) {
                        Text("All Types").tag(nil as TransactionType?)
                        Label("Expenses", systemImage: TransactionType.expense.sfSymbol).tag(Optional(TransactionType.expense))
                        if scopeStart == nil && spendingScope == nil {
                            Label("Income", systemImage: TransactionType.income.sfSymbol).tag(Optional(TransactionType.income))
                            Label("Transfers", systemImage: TransactionType.transfer.sfSymbol).tag(Optional(TransactionType.transfer))
                        }
                    }
                } label: {
                    let isTypeSelected = selectedTransactionType != nil || spendingScope != nil || scopeStart != nil
                    SpendyFilterControl(title: typeButtonLabel, systemImage: "arrow.up.arrow.down",
                        isSelected: isTypeSelected,
                        selectedSymbol: selectedTransactionType?.sfSymbol ?? "arrow.up.right",
                        size: .small)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("transactions-filter-type")
            }
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 16)
        }
        .accessibilityIdentifier("transactionFilters")
    }
    
    // MARK: - 3. Individual Transaction Card (Matching Category Card Design)
    private func transactionCard(_ tx: Transaction) -> some View {
        Button {
            HapticsManager.shared.trigger(.selection)
            inspectingTransaction = tx
        } label: {
            TransactionRowView(transaction: tx)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                HapticsManager.shared.trigger(.light)
                editingTransaction = tx
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            
            Button {
                HapticsManager.shared.trigger(.light)
                let copy = Transaction(
                    id: UUID(),
                    title: tx.title,
                    amount: tx.amount,
                    type: tx.type,
                    categoryId: tx.categoryId,
                    accountId: tx.accountId,
                    toAccountId: tx.toAccountId,
                    date: Date(),
                    notes: tx.notes,
                    subscriptionId: tx.subscriptionId
                )
                store.addTransaction(copy)
            } label: {
                Label("Duplicate", systemImage: "doc.on.doc")
            }
            
            Button {
                HapticsManager.shared.trigger(.light)
                UIPasteboard.general.string = "\(tx.amount)"
            } label: {
                Label("Copy Amount", systemImage: "doc.on.clipboard")
            }
            
            Divider()
            
            Button(role: .destructive) {
                HapticsManager.shared.trigger(.warning)
                withAnimation(AppMotion.snappySpring) {
                    store.deleteTransaction(id: tx.id)
                }
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }
    
    private func formattedGroupNetTotal(_ net: Double) -> String {
        let sym = store.currencySymbol
        let absFormatted = abs(net).formattedCurrency(symbol: sym, decimals: 0)
        if net < 0 {
            return "-\(absFormatted)"
        } else if net > 0 {
            return "+\(absFormatted)"
        } else {
            return absFormatted
        }
    }
    
    private var emptyStateView: some View {
        let hasFilters = !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || selectedCategoryIDs != nil || selectedAccountId != nil || selectedTransactionType != nil
        let isScoped = spendingScope != nil || scopeStart != nil || scopeAccountID != nil
        return ContentUnavailableView {
            Label(hasFilters ? "No matching transactions" : "No transactions yet",
                  systemImage: hasFilters ? "magnifyingglass" : "list.bullet.rectangle")
        } description: {
            Text(hasFilters ? "Try clearing your search and filters."
                : isScoped ? "No transactions recorded for this selection." : "Add your first transaction to start tracking.")
        } actions: {
            if hasFilters || !isScoped {
                Button(hasFilters ? "Clear search and filters" : "Add transaction") {
                    if hasFilters {
                        searchQuery = ""
                        selectedCategoryIDs = nil
                        selectedAccountId = nil
                        selectedTransactionType = nil
                        isSearchPresented = false
                    } else { showAddTransaction = true }
                }
                .buttonStyle(.plain)
                .font(.body.weight(.semibold))
                .frame(minHeight: 44)
            }
        }
        .accessibilityIdentifier("transactions-empty-state")
    }

}

#Preview {
    AllTransactionsView()
        .environment(ExpenseStore())
}
