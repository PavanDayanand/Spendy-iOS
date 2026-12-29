//
//  ManageView.swift
//  Spendy
//
//  Subscriptions dashboard: uncarded monthly total, sentence insights,
//  and a single grouped list card.
//

import SwiftUI
import TipKit

// MARK: - Subscriptions Full-Screen View

struct SubscriptionsView: View {
    @Environment(\.spendyTipsAllowed) private var tipsAllowed
    @Environment(ExpenseStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var isPushed: Bool = false
    var initialSelectedSubscriptionId: String? = nil

    @State private var showAddSubscription: Bool = false
    @State private var pendingSubscriptionEdit: Subscription? = nil
    @State private var subscriptionToEdit: Subscription? = nil
    @State private var selectedSubscriptionForDetail: Subscription? = nil
    @State private var showTrackedSubscriptions = true
    @State private var showCancelledSubs = false
    @State private var subscriptionToDelete: Subscription?
    @State private var cachedInsights: [InsightMoment] = []
    @Namespace private var subscriptionTransitions

    // MARK: - Cached / Lightweight Snapshot Helpers

    private struct SubscriptionsSnapshot {
        let activeAndTrial: [Subscription]
        let cancelled: [Subscription]
        let displayed: [Subscription]
        let activeCount: Int
        let overdueCount: Int
        let totalMonthly: Double
        let totalAnnual: Double
        let chargesThisMonth: Double
        let nextUpcoming: Subscription?
        let summaryBadges: [BadgeItem]
        let todayStart: Date
    }

    private var insightCacheKey: String {
        let subsSignature = store.subscriptions
            .map { "\($0.id.uuidString):\($0.amount):\($0.status):\($0.isPaused):\($0.nextBillingDate.timeIntervalSince1970)" }
            .joined(separator: "|")
        return "\(store.insightsEnabled)|\(store.currencySymbol)|\(store.budget.amount)|\(store.transactions.count)|\(subsSignature)"
    }

    private func makeSnapshot() -> SubscriptionsSnapshot {
        let calendar = Calendar.current
        let now = Date()
        let todayStart = calendar.startOfDay(for: now)

        var activeAndTrial: [Subscription] = []
        var cancelled: [Subscription] = []
        activeAndTrial.reserveCapacity(store.subscriptions.count)

        var activeCount = 0
        var overdueCount = 0
        var totalMonthly = 0.0
        var chargesThisMonth = 0.0

        for sub in store.subscriptions {
            if sub.isCancelled {
                cancelled.append(sub)
                continue
            }
            activeAndTrial.append(sub)

            let isOverdue = sub.isOverdue
            if isOverdue { overdueCount += 1 }
            if !sub.isTrial && !sub.isPaused {
                activeCount += 1
                switch sub.cycle {
                case .monthly: totalMonthly += sub.amount
                case .yearly:  totalMonthly += sub.amount / 12.0
                case .weekly:  totalMonthly += sub.amount * 4.33
                }
            }
            if !sub.isPaused {
                let due = sub.nextBillingDate
                if isOverdue
                    || (calendar.isDate(due, equalTo: now, toGranularity: .month)
                        && calendar.isDate(due, equalTo: now, toGranularity: .year)) {
                    chargesThisMonth += sub.amount
                }
            }
        }

        let displayed = activeAndTrial.sorted { a, b in
            if a.isOverdue != b.isOverdue { return a.isOverdue && !b.isOverdue }
            if a.isDueSoon != b.isDueSoon { return a.isDueSoon && !b.isDueSoon }
            return a.nextBillingDate < b.nextBillingDate
        }

        let nextUpcoming = activeAndTrial
            .filter { !$0.isPaused && !$0.isOverdue }
            .min { $0.nextBillingDate < $1.nextBillingDate }

        let summaryBadges = activeAndTrial
            .sorted { $0.amount > $1.amount }
            .prefix(3)
            .map { BadgeItem(id: $0.id.uuidString, icon: $0.sfSymbol, color: $0.color, name: $0.name) }

        return SubscriptionsSnapshot(
            activeAndTrial: activeAndTrial,
            cancelled: cancelled,
            displayed: displayed,
            activeCount: activeCount,
            overdueCount: overdueCount,
            totalMonthly: totalMonthly,
            totalAnnual: totalMonthly * 12.0,
            chargesThisMonth: chargesThisMonth,
            nextUpcoming: nextUpcoming,
            summaryBadges: summaryBadges,
            todayStart: todayStart
        )
    }

    private func computeInsights(nextUpcoming: Subscription?) -> [InsightMoment] {
        guard store.insightsEnabled else { return [] }
        let facts = InsightFactsExtractor.extractFacts(
            transactions: store.transactions,
            budget: store.budget,
            categories: store.categories,
            subscriptions: store.subscriptions
        )
        let moments = InsightDecisionEngine.shared.evaluate(
            facts: facts,
            surface: .subscriptions,
            currencySymbol: store.currencySymbol
        )
        let featuredRenewal = nextUpcoming.map { "sub_due_\($0.id.uuidString)" }
        return Array(moments.filter { moment in
            !moment.isInsufficientData
                && moment.candidateId.lowercased() != featuredRenewal?.lowercased()
        }.prefix(5))
    }
    
    private var groupedCardBackground: some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(SpendyColors.cardBackground)
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(SpendyColors.separator, lineWidth: 0.8)
            }
    }

    // MARK: - Body

    var body: some View {
        let snapshot = makeSnapshot()
        return ZStack {
            SpendyColors.appBackground.ignoresSafeArea()

            GeometryReader { geometry in
                if SpendyAdaptiveLayout.usesTabletPanes(in: geometry) {
                    SpendyScrollableColumns {
                        summaryCard(snapshot: snapshot, showsBackground: false)
                        HStack(spacing: 12) {
                            subscriptionMetric("Active", value: "\(snapshot.activeCount)")
                            subscriptionMetric("Annual", value: snapshot.totalAnnual.formattedCurrency(symbol: store.currencySymbol, decimals: 0))
                        }
                        if !snapshot.cancelled.isEmpty {
                            pastAndCancelledSection(cancelledSubs: snapshot.cancelled)
                        }
                    } secondary: {
                        subscriptionsListSection(snapshot: snapshot)
                    }
                } else {
                ScrollView(showsIndicators: false) {
                    let wide = geometry.size.width >= 800 && !dynamicTypeSize.isAccessibilitySize
                    let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 24)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 20))
                    layout {
                        summaryCard(snapshot: snapshot)
                            .padding(.horizontal, 20)
                            .padding(.top, isPushed ? 12 : 2)

                        VStack(alignment: .leading, spacing: 20) {
                            subscriptionsListSection(snapshot: snapshot)

                            if !snapshot.cancelled.isEmpty {
                                pastAndCancelledSection(cancelledSubs: snapshot.cancelled)
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    .padding(.bottom, 24)
                    .frame(maxWidth: wide ? 1100 : 760)
                    .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
                }
            }
        }
        .navigationTitle("Subscriptions")
        .navigationBarTitleDisplayMode(isPushed ? .inline : .large)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Add Subscription", systemImage: "plus") { showAddSubscription = true }
                    .accessibilityIdentifier("subscriptions-add")
            }
        }
        .task(id: insightCacheKey) {
            let next = store.subscriptions
                .filter { !$0.isCancelled && !$0.isPaused && !$0.isOverdue }
                .min { $0.nextBillingDate < $1.nextBillingDate }
            // Let the tab transition render its first frame before running insight analysis.
            await Task.yield()
            guard !Task.isCancelled else { return }
            cachedInsights = computeInsights(nextUpcoming: next)
        }
        .task {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            NotificationManager.shared.refresh(from: store)
        }
        .sheet(isPresented: $showAddSubscription) {
            AddSubscriptionSheet()
        }
        .sheet(item: $subscriptionToEdit) { sub in
            AddSubscriptionSheet(subscriptionToEdit: sub)
        }
        .sheet(item: $selectedSubscriptionForDetail, onDismiss: {
            subscriptionToEdit = pendingSubscriptionEdit
            pendingSubscriptionEdit = nil
        }) { sub in
            SubscriptionQuickActionSheet(sub: sub) { subToEdit in
                pendingSubscriptionEdit = subToEdit
                selectedSubscriptionForDetail = nil
            }
        }
        .subscriptionDeleteConfirmation($subscriptionToDelete) { store.deleteSubscription(id: $0.id) }
        .onAppear {
            selectInitialSubscriptionIfNeeded()
        }
        .task(id: initialSelectedSubscriptionId) {
            selectInitialSubscriptionIfNeeded()
        }
    }
    
    private func selectInitialSubscriptionIfNeeded() {
        if let targetId = initialSelectedSubscriptionId,
           let match = store.subscriptions.first(where: { $0.id.uuidString.lowercased() == targetId.lowercased() }) {
            selectedSubscriptionForDetail = match
        }
    }



    // Typealias for backwards compatibility

    typealias ManageView = SubscriptionsView

    // MARK: - Summary card (amount + icons on one row, insight in the card)

    private func subscriptionMetric(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline).foregroundStyle(SpendyColors.textSecondary)
            Text(value).font(.title2.bold().monospacedDigit())
                .foregroundStyle(SpendyColors.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity, minHeight: 90, alignment: .leading)
        .padding(16)
    }

    private func summaryCard(snapshot: SubscriptionsSnapshot, showsBackground: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Monthly commitment")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(SpendyColors.textSecondary)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    monthlyAmount(snapshot.totalMonthly).fixedSize()
                    Spacer(minLength: 0)
                    if !snapshot.summaryBadges.isEmpty {
                        OverlappingBadgeCluster(items: snapshot.summaryBadges, badgeSize: 32)
                            .accessibilityHidden(true)
                    }
                }
                monthlyAmount(snapshot.totalMonthly)
            }
            heroSecondaryLine(snapshot: snapshot)

            if let next = snapshot.nextUpcoming {
                Divider().padding(.vertical, 4)
                nextBillRow(next, todayStart: snapshot.todayStart)
            }

            if !cachedInsights.isEmpty {
                Divider().padding(.vertical, 4)
                SpendyInsightSummary(moments: cachedInsights, onSelect: handleInsightDestination)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background { if showsBackground { groupedCardBackground } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Monthly subscription total")
    }

    private func monthlyAmount(_ value: Double) -> some View {
        Text(value.formattedCurrency(symbol: store.currencySymbol, decimals: 2))
            .font(.largeTitle.weight(.bold).monospacedDigit())
            .foregroundStyle(SpendyColors.textPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .contentTransition(.numericText())
    }

    private func heroSecondaryLine(snapshot: SubscriptionsSnapshot) -> some View {
        HStack(spacing: 6) {
            Text("\(snapshot.totalAnnual.formattedCurrency(symbol: store.currencySymbol, decimals: 0))/yr")
                .font(AppTypography.footnoteMedium)
                .foregroundStyle(SpendyColors.textSecondary)

            if snapshot.chargesThisMonth > 0 {
                Text("·")
                    .foregroundStyle(SpendyColors.textTertiary)
                Text("\(snapshot.chargesThisMonth.formattedCurrency(symbol: store.currencySymbol, decimals: 0)) this month")
                    .font(AppTypography.footnoteMedium.weight(.semibold))
                    .foregroundStyle(snapshot.overdueCount > 0 ? SpendyColors.expenseRed : SpendyColors.textSecondary)
            } else {
                Text("·")
                    .foregroundStyle(SpendyColors.textTertiary)
                Text("\(snapshot.activeCount) active")
                    .font(AppTypography.footnoteMedium)
                    .foregroundStyle(SpendyColors.textSecondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private func nextBillRow(_ sub: Subscription, todayStart: Date) -> some View {
        let dueText = relativeDueText(for: sub.nextBillingDate, isTrial: sub.isTrial, todayStart: todayStart)
        return Button {
            HapticsManager.shared.trigger(.selection)
            selectedSubscriptionForDetail = sub
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(sub.isTrial ? "Next trial ending" : "Next payment")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(SpendyColors.textSecondary)
                    Text(sub.name)
                        .font(.headline)
                        .foregroundStyle(SpendyColors.textPrimary)
                    Text(dueText)
                        .font(.footnote)
                        .foregroundStyle(SpendyColors.textSecondary)
                }

                Spacer(minLength: 8)
                
                Text(sub.amount.formattedCurrency(symbol: store.currencySymbol))
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(SpendyColors.textPrimary)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(SpendyColors.textTertiary)
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .spendyNavigationSource(AppTransitionIDs.nextBill(sub.id), in: subscriptionTransitions)
        .accessibilityLabel("Next up \(sub.name)")
        .accessibilityValue("\(sub.amount.formattedCurrency(symbol: store.currencySymbol)), \(dueText)")
    }

    private func handleInsightDestination(_ destination: InsightDestination) {
        if case .subscriptionDetail(let id) = destination {
            if let match = store.subscriptions.first(where: { $0.id.uuidString.lowercased() == id.lowercased() }) {
                selectedSubscriptionForDetail = match
            }
        }
    }

    // MARK: - Subscriptions List Section

    private func subscriptionsListSection(snapshot: SubscriptionsSnapshot) -> some View {
        let firstID = snapshot.displayed.first?.id
        return Group {
            if snapshot.displayed.isEmpty {
                emptyState
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    sectionDisclosure(
                        "Tracked subscriptions",
                        count: snapshot.displayed.count,
                        isExpanded: $showTrackedSubscriptions
                    )
                    .accessibilityIdentifier("tracked-subscriptions-disclosure")

                    if showTrackedSubscriptions {
                        SpendyGroupedList(
                            items: snapshot.displayed,
                            iconWidth: SubscriptionProgressRingBadge.Size.medium.outerDimension,
                            rowSpacing: 14
                        ) { sub in
                            subscriptionRowCard(sub: sub, isFirst: sub.id == firstID, todayStart: snapshot.todayStart)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Subscription Row Card

    private func subscriptionRowCard(sub: Subscription, isFirst: Bool, todayStart: Date) -> some View {
        Button(action: {
            HapticsManager.shared.trigger(.selection)
            selectedSubscriptionForDetail = sub
        }) {
            SpendyRowContent(spacing: 14) {
                SubscriptionProgressRingBadge(
                    subscription: sub,
                    size: .medium
                )
            } content: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(sub.name)
                        .font(AppTypography.rowTitle)
                        .foregroundStyle(
                            sub.isPaused
                                ? SpendyColors.textTertiary
                                : SpendyColors.textPrimary
                        )
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        Text(sub.cycle.label)
                            .font(AppTypography.footnoteMedium)
                            .foregroundStyle(SpendyColors.textSecondary)

                        Text("·")
                            .font(.system(size: 10))
                            .foregroundStyle(SpendyColors.textTertiary)

                        Text(relativeDueText(for: sub.nextBillingDate, isTrial: sub.isTrial, todayStart: todayStart))
                            .font(AppTypography.footnoteMedium.weight(.semibold))
                            .foregroundStyle(dueColor(for: sub.nextBillingDate, todayStart: todayStart))
                            .lineLimit(1)

                        statusBadge(for: sub)
                    }
                    .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

            } value: {
                Text(sub.amount.formattedCurrency(symbol: store.currencySymbol, decimals: 2))
                    .spendyRowAmount()
                    .foregroundStyle(
                        sub.isPaused
                            ? SpendyColors.textTertiary
                            : SpendyColors.textPrimary
                    )
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .spendyNavigationSource(AppTransitionIDs.subscriptionRow(sub.id), in: subscriptionTransitions)
        .popoverTip(tipsAllowed && store.hasCompletedOnboarding && isFirst && selectedSubscriptionForDetail == nil && !showAddSubscription && subscriptionToEdit == nil ? SubscriptionActionsTip() : nil)
        .contextMenu {
            Button {
                HapticsManager.shared.trigger(.light)
                selectedSubscriptionForDetail = sub
            } label: {
                Label("View Details", systemImage: "info.circle")
            }

            Button {
                HapticsManager.shared.trigger(.light)
                SubscriptionActionsTip().invalidate(reason: .actionPerformed)
                subscriptionToEdit = sub
            } label: {
                Label("Edit Subscription", systemImage: "pencil")
            }

            Button {
                HapticsManager.shared.trigger(.light)
                SubscriptionActionsTip().invalidate(reason: .actionPerformed)
                store.toggleSubscriptionPause(id: sub.id)
            } label: {
                Label(
                    sub.isPaused ? "Resume Subscription" : "Pause Subscription",
                    systemImage: sub.isPaused ? "play.fill" : "pause.fill"
                )
            }

            Button {
                HapticsManager.shared.trigger(.light)
                SubscriptionActionsTip().invalidate(reason: .actionPerformed)
                store.cancelSubscription(id: sub.id)
            } label: {
                Label("Cancel Subscription", systemImage: "xmark.circle")
            }

            Divider()

            Button(role: .destructive) {
                subscriptionToDelete = sub
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func statusBadge(for sub: Subscription) -> some View {
        if sub.isTrial {
            Text("Trial")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(SpendyColors.warningOrange)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(SpendyColors.warningOrange.opacity(0.14), in: Capsule())
        } else if sub.isPaused {
            Text("Paused")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(SpendyColors.textTertiary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(SpendyColors.separator, in: Capsule())
        }
    }

    // MARK: - Empty State
    private var emptyState: some View {
        SpendyPlainEmptyState(
            title: "No subscriptions yet",
            message: "Keep your recurring payments and upcoming renewals together.",
            icon: "arrow.trianglehead.2.clockwise.rotate.90",
            actionTitle: "Add subscription"
        ) {
            showAddSubscription = true
        }
    }

    // MARK: - Past & Cancelled Section

    @ViewBuilder
    private func pastAndCancelledSection(cancelledSubs: [Subscription]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionDisclosure("Past & cancelled", count: cancelledSubs.count, isExpanded: $showCancelledSubs)
                .accessibilityIdentifier("past-subscriptions-disclosure")

            if showCancelledSubs {
                SpendyGroupedList(items: cancelledSubs,
                    iconWidth: SpendyIconBadge.Size.small.dimension,
                    rowSpacing: 14) { sub in
                    cancelledRow(sub)
                }
            }
        }
    }

    private func sectionDisclosure(_ title: String, count: Int, isExpanded: Binding<Bool>) -> some View {
        Button {
            HapticsManager.shared.trigger(.selection)
            withAnimation(reduceMotion ? nil : AppMotion.snappySpring) {
                isExpanded.wrappedValue.toggle()
            }
        } label: {
            HStack(spacing: 8) {
                Text(title).font(.headline)
                Text(count, format: .number)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(SpendyColors.textSecondary)
                Spacer()
                Image(systemName: SFIcons.chevronDown)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(SpendyColors.textSecondary)
                    .rotationEffect(.degrees(isExpanded.wrappedValue ? 180 : 0))
            }
            .foregroundStyle(SpendyColors.textPrimary)
            .padding(.horizontal, 4)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue("\(count), \(isExpanded.wrappedValue ? "Expanded" : "Collapsed")")
    }

    private func cancelledRow(_ sub: Subscription) -> some View {
        Button {
            selectedSubscriptionForDetail = sub
        } label: {
            SpendyRowContent(spacing: 14) {
                SpendyIconBadge(
                    sfSymbol: sub.sfSymbol,
                    color: SpendyColors.separator,
                    size: .small,
                    style: .circle,
                    monogramName: sub.name
                )

            } content: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(sub.name)
                        .font(AppTypography.rowTitle)
                        .foregroundStyle(SpendyColors.textSecondary)
                    Text("Cancelled")
                        .font(AppTypography.footnoteMedium)
                        .foregroundStyle(SpendyColors.expenseRed.opacity(0.85))
                }

            } value: {
                Text(sub.amount.formattedCurrency(symbol: store.currencySymbol))
                    .spendyRowAmount()
                    .foregroundStyle(SpendyColors.textTertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .contextMenu {
            Button {
                var updated = sub
                updated.status = "active"
                updated.isPaused = false
                store.updateSubscription(updated)
            } label: {
                Label("Reactivate", systemImage: "arrow.clockwise")
            }
            Button(role: .destructive) {
                subscriptionToDelete = sub
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }
}

// MARK: - Helper Functions

fileprivate func relativeDueText(for date: Date, isTrial: Bool, todayStart: Date) -> String {
    let calendar = Calendar.current
    let target = calendar.startOfDay(for: date)
    let days = calendar.dateComponents([.day], from: todayStart, to: target).day ?? 0
    let prefix = isTrial ? "Ends" : "Due"
    if days < 0        { return "\(abs(days))d overdue" }
    else if days == 0  { return "\(prefix) today" }
    else if days == 1  { return "\(prefix) tomorrow" }
    else if days <= 10 { return "\(prefix) in \(days)d" }
    else {
        return "\(prefix) \(SpendyDateFormatterCache.monthDay.string(from: date))"
    }
}

fileprivate func dueColor(for date: Date, todayStart: Date) -> Color {
    let calendar = Calendar.current
    let days = calendar.dateComponents(
        [.day],
        from: todayStart,
        to: calendar.startOfDay(for: date)
    ).day ?? 0
    if days < 0    { return SpendyColors.expenseRed }
    if days <= 3   { return SpendyColors.warningOrange }
    return SpendyColors.textTertiary
}
