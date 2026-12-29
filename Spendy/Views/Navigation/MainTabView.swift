//
//  MainTabView.swift
//  Spendy
//
//  Adaptive system tabs with the existing floating dock in compact, horizontal-bar layouts.
//

import SwiftUI

struct MainTabView: View {
    @Environment(ExpenseStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var windowSize: CGSize = .zero
    @State private var selectedTab: AppTab = .home
    @State private var showAddTransaction: Bool = false
    @State private var isHomeDrawerExpanded: Bool = false
    @State private var isHomeSubpageActive: Bool = false
    @State private var isAnalyticsSubpageActive: Bool = false
    @State private var quickActionManager = QuickActionManager.shared
    @State private var navigationPlacement: SpendySystemNavigationPreference.Placement = .compact
    @State private var showReceiptSourceChoices = false

    private var usesSystemNavigation: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.environment["SPENDY_UI_TEST_SYSTEM_NAVIGATION"] == "1" { return true }
        #endif
        return navigationPlacement == .vertical || (navigationPlacement == .regular && !usesPortraitDock)
    }

    private var usesPortraitDock: Bool {
        windowSize.width >= 600 && windowSize.height > windowSize.width
    }

    @AppStorage("hasSeenReceiptScanIntroduction") private var hasSeenReceiptIntroduction = false
    @State private var receiptSheet: HomeReceiptSheet?
    @State private var pendingReceiptSheet: HomeReceiptSheet?
    @State private var openReceiptMenuOnDismiss = false
    @State private var receiptMenuRequest = 0
    @State private var showReceiptPhotos = false
    @State private var openReceiptPhotosOnDismiss = false
    @State private var pendingReceiptPhoto: UIImage?
    @State private var receiptImportError: String?
    @State private var receiptToEdit: ReceiptScanResult?
    @State private var pendingReceiptEdit: ReceiptScanResult?

    private var isDockVisible: Bool {
        switch selectedTab {
        case .home:
            return !isHomeSubpageActive
        case .analytics:
            return !isAnalyticsSubpageActive
        case .subscriptions, .quickAdd:
            return true
        }
    }

    private var floatsDockOverHome: Bool {
        selectedTab == .home && !usesSystemNavigation && horizontalSizeClass != .regular
            && windowSize.width < 600 && windowSize.height >= 650
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            // Main Screen Content
            TabView(selection: $selectedTab) {
                Tab("Home", systemImage: "house", value: AppTab.home) {
                    DashboardView(
                        showAddTransaction: $showAddTransaction,
                        selectedTab: $selectedTab,
                        isSheetExpandedBinding: $isHomeDrawerExpanded,
                        isSubpageActiveBinding: $isHomeSubpageActive,
                        onReceiptSources: requestReceiptSources
                    )
                    .environment(\.spendyTipsAllowed, selectedTab == .home && !showAddTransaction && receiptSheet == nil && !showReceiptPhotos)
                }

                Tab("Subscriptions", systemImage: SFIcons.subscriptions, value: AppTab.subscriptions) {
                    NavigationStack {
                        SubscriptionsView()
                            .modifier(SpendyNavigationAdaptation())
                    }
                    .environment(\.spendyTipsAllowed, selectedTab == .subscriptions && !showAddTransaction)
                }

                Tab("Stats", systemImage: SFIcons.tabAnalyticsOutline, value: AppTab.analytics) {
                    NavigationStack {
                        AnalyticsView(
                            selectedTab: $selectedTab,
                            isSubpageActiveBinding: $isAnalyticsSubpageActive
                        )
                        .modifier(SpendyNavigationAdaptation(hidesTabBar: isAnalyticsSubpageActive))
                    }
                    .environment(\.spendyTipsAllowed, selectedTab == .analytics && !showAddTransaction)
                }
            }
            .tabViewStyle(.tabBarOnly)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if floatsDockOverHome && isDockVisible { dock }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { windowSize = $0 }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !floatsDockOverHome && !usesSystemNavigation && isDockVisible { dock }
        }
        .overlay(alignment: .top) {
            SpendyStatusPillOverlay()
        }
        .environment(\.spendyUsesSystemNavigation, usesSystemNavigation)
        .environment(\.spendyFloatsHomeDock, floatsDockOverHome)
        .environment(\.spendyUsesPortraitDock, usesPortraitDock && !usesSystemNavigation)
        .onPreferenceChange(SpendySystemNavigationPreference.self) { navigationPlacement = $0 }
        .confirmationDialog("Receipt image", isPresented: $showReceiptSourceChoices, titleVisibility: .visible) {
            Button("Scan with camera", systemImage: "camera") { selectReceiptSource(.camera) }
            Button("Choose photo", systemImage: "photo") { selectReceiptSource(.photos) }
            Button("Paste image", systemImage: "document.on.clipboard") { selectReceiptSource(.paste) }
            Button("Cancel", role: .cancel) {}
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        #if DEBUG
        .overlay(alignment: .topLeading) {
            if ProcessInfo.processInfo.environment["SPENDY_UI_TEST_ACTION_PAYLOAD"] != nil {
                ReceiptActionTestHost().padding(20)
            }
        }
        #endif
        .fullScreenCover(isPresented: $showAddTransaction, onDismiss: {
            receiptToEdit = nil
            openReceivedReceipt()
            openRequestedReceiptCamera()
        }) {
            AddTransactionView(scannedReceipt: receiptToEdit)
        }
        .sheet(item: $receiptSheet, onDismiss: receiptSheetDismissed) { sheet in
            switch sheet {
            case .introduction:
                ReceiptScanIntroductionSheet {
                    hasSeenReceiptIntroduction = true
                    openReceiptMenuOnDismiss = true
                    receiptSheet = nil
                }
            case .camera:
                ReceiptCameraFlow(onCancel: { receiptSheet = nil }, onChoosePhoto: {
                    openReceiptPhotosOnDismiss = true
                    receiptSheet = nil
                }) { image in
                    receiptReview([image])
                }
            case .review(let images):
                receiptReview(images)
            }
        }
        .background(ReceiptPhotoPickerPresenter(isPresented: $showReceiptPhotos, onSelect: { image in
            pendingReceiptPhoto = image
        }, onDismiss: {
            if quickActionManager.receivedReceiptImages != nil {
                pendingReceiptPhoto = nil
                openReceivedReceipt()
            } else if let image = pendingReceiptPhoto {
                pendingReceiptPhoto = nil
                receiptSheet = .review([image])
            }
        }))
        .alert("Receipt image", isPresented: Binding(
            get: { receiptImportError != nil },
            set: { if !$0 { receiptImportError = nil } }
        )) {
            Button("OK", role: .cancel) { receiptImportError = nil }
        } message: { Text(receiptImportError ?? "") }
        .onChange(of: quickActionManager.shouldPresentQuickAdd) { _, shouldPresent in
            if shouldPresent {
                showAddTransaction = true
                quickActionManager.shouldPresentQuickAdd = false
            }
        }
        .onChange(of: quickActionManager.shouldPresentReceiptScan) { _, shouldPresent in
            if shouldPresent { openRequestedReceiptCamera() }
        }
        .onChange(of: quickActionManager.receivedReceiptImages) { _, _ in openReceivedReceipt() }
        .onChange(of: quickActionManager.receiptFileImportError) { _, error in
            guard let error else { return }
            receiptImportError = error
            quickActionManager.receiptFileImportError = nil
        }
        .onAppear {
            openReceivedReceipt()
            openRequestedReceiptCamera()
        }
        .onChange(of: quickActionManager.targetTab) { _, target in
            if let target {
                if target == .quickAdd {
                    showAddTransaction = true
                } else {
                    withAnimation(reduceMotion ? nil : AppMotion.snappySpring) { selectedTab = target }
                }
                quickActionManager.targetTab = nil
            }
        }
    }

    private var dock: some View {
        GlassTabBar(
            selectedTab: $selectedTab,
            isExpanded: selectedTab == .home ? isHomeDrawerExpanded : true,
            onQuickAdd: {
                receiptToEdit = nil
                showAddTransaction = true
            },
            receiptNeedsIntroduction: !hasSeenReceiptIntroduction,
            receiptMenuRequest: receiptMenuRequest,
            onReceiptIntroduction: { receiptSheet = .introduction },
            onReceiptSource: selectReceiptSource
        )
        .padding(.bottom, 6)
    }

    private func requestReceiptSources() {
        if hasSeenReceiptIntroduction { showReceiptSourceChoices = true }
        else { receiptSheet = .introduction }
    }

    private func openRequestedReceiptCamera() {
        guard quickActionManager.shouldPresentReceiptScan else { return }
        if showAddTransaction {
            showAddTransaction = false
            return // Present from the cover's onDismiss, after the form is gone.
        }
        quickActionManager.shouldPresentReceiptScan = false
        selectedTab = .home
        if receiptSheet != nil {
            pendingReceiptSheet = .camera
            receiptSheet = nil
        } else {
            receiptSheet = .camera
        }
    }

    private func openReceivedReceipt() {
        if let error = quickActionManager.receiptFileImportError {
            receiptImportError = error
            quickActionManager.receiptFileImportError = nil
        }
        guard let images = quickActionManager.receivedReceiptImages else { return }
        pendingReceiptPhoto = nil
        pendingReceiptEdit = nil
        openReceiptMenuOnDismiss = false
        openReceiptPhotosOnDismiss = false
        if showReceiptPhotos {
            showReceiptPhotos = false
            return // Finish dismissing the picker before presenting the received image.
        }
        if showAddTransaction {
            showAddTransaction = false
            return
        }
        quickActionManager.receivedReceiptImages = nil
        selectedTab = .home
        if receiptSheet != nil {
            pendingReceiptSheet = .review(images)
            receiptSheet = nil
        } else {
            receiptSheet = .review(images)
        }
    }

    private func selectReceiptSource(_ source: ReceiptSourceMenuButton.Source) {
        switch source {
        case .paste:
            guard let image = ReceiptImageClipboard.image else {
                receiptImportError = "Copy a receipt image first, then choose Paste image again."
                return
            }
            receiptSheet = .review([image])
        case .photos: showReceiptPhotos = true
        case .camera: receiptSheet = .camera
        }
    }

    private func receiptReview(_ images: [UIImage]) -> some View {
        ReceiptScannerSheet(images: images, initialAccountId: store.accounts.first?.id,
            onEditResult: { result in
                pendingReceiptEdit = result
                receiptSheet = nil
            }, onAddResult: addReceiptTransaction)
    }

    private func receiptSheetDismissed() {
        if let result = pendingReceiptEdit {
            pendingReceiptEdit = nil
            receiptToEdit = result
            showAddTransaction = true
        } else if let sheet = pendingReceiptSheet {
            pendingReceiptSheet = nil
            receiptSheet = sheet
        } else if openReceiptPhotosOnDismiss {
            openReceiptPhotosOnDismiss = false
            showReceiptPhotos = true
        } else if openReceiptMenuOnDismiss {
            openReceiptMenuOnDismiss = false
            if usesSystemNavigation { showReceiptSourceChoices = true }
            else { receiptMenuRequest += 1 }
        }
    }

    private func addReceiptTransaction(_ result: ReceiptScanResult) {
        guard result.totalAmount > 0, result.hasDetectedDate,
              result.paymentStatus != .pending, result.paymentStatus != .failed,
              result.currencySymbol == store.currencySymbol,
              let accountID = result.suggestedAccountId,
              store.accounts.contains(where: { $0.id == accountID }) else { return }
        let categoryID: String
        if let suggested = result.suggestedCategoryId?.trimmingCharacters(in: .whitespacesAndNewlines),
           !suggested.isEmpty {
            guard store.categories.contains(where: { $0.id == suggested && $0.type == result.transactionType }) else { return }
            categoryID = suggested
        } else {
            categoryID = ""
        }
        let rawTitle = result.merchantName.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = rawTitle.isEmpty
            ? (categoryID.isEmpty ? "Receipt" : store.category(for: categoryID).label)
            : rawTitle
        HapticsManager.shared.trigger(.success)
        store.addTransaction(Transaction(title: title, amount: result.totalAmount,
            type: result.transactionType, categoryId: categoryID, accountId: accountID, date: result.date))
        receiptSheet = nil
    }

}
