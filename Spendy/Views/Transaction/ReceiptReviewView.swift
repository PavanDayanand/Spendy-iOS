//
//  ReceiptReviewView.swift
//  Spendy
//
//  A receipt report using the same hero and details layout as View Transaction.
//

import SwiftUI

struct ReceiptReviewView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var images: [UIImage]
    var categories: [Category]
    var accounts: [Account]
    var currencySymbol: String
    var balances: [String: Double]? = nil
    var sharedText: String? = nil
    var allowsIntelligence = true
    var onClose: (() -> Void)? = nil
    var categoryCreation: ((TransactionType, @escaping (Category) -> Void) -> AnyView)? = nil
    var initialAccountId: String?
    var initialCategoryId: String?
    var previousCategory: ((ReceiptScanResult) -> String?)? = nil
    var onEditResult: ((ReceiptScanResult) -> Void)? = nil
    var onAddResult: (ReceiptScanResult) throws -> Void

    @State private var isScanning = true
    @State private var isUsingAppleIntelligence = false
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var scanResult: ReceiptScanResult?
    @State private var addError: String?
    @State private var showCurrencyNotice = false
    @State private var isFinishing = false
    @State private var activeField: ReceiptReviewField?
    @State private var pendingCategoryCreation = false
    @Namespace private var sheetNamespace

    private var merchant: String {
        guard let result = scanResult else { return "" }
        let name = result.merchantName.trimmingCharacters(in: .whitespacesAndNewlines)
        return ["Merchant", "Scanned Expense", "Scanned Receipt"].contains(name) ? "" : name
    }

    private var category: Category? {
        let id = scanResult?.suggestedCategoryId ?? initialCategoryId
        return categories.first(where: { $0.id == id && $0.type == (scanResult?.transactionType ?? .expense) })
    }

    private var account: Account? {
        let id = scanResult?.suggestedAccountId ?? initialAccountId
        return accounts.first(where: { $0.id == id })
    }

    private var canAdd: Bool {
        guard let result = scanResult else { return false }
        return !isFinishing && result.totalAmount.isFinite && result.totalAmount > 0 && account != nil
            && result.currencySymbol == currencySymbol && result.hasDetectedDate
            && result.paymentStatus != .pending && result.paymentStatus != .failed
    }

    var body: some View {
        Group {
            if isScanning {
                GeometryReader { geometry in
                    ScrollView {
                        loadingView.frame(minHeight: geometry.size.height)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
            } else if let result = scanResult {
                reportView(result)
                    .safeAreaBar(edge: .bottom, spacing: 0) {
                        addTransactionButton
                    }
                    .scrollEdgeEffectStyle(.soft, for: .bottom)
            }

        }
        .safeAreaBar(edge: .top, spacing: 0) {
            topActionBar
                .padding(.horizontal, 20)
                .padding(.top, 16)
        }
        .frame(maxHeight: .infinity)
        .sheet(item: $activeField, onDismiss: {
            if pendingCategoryCreation {
                pendingCategoryCreation = false
                activeField = .createCategory
            }
        }) { field in
            switch field {
            case .amount:
                ReceiptAmountEditor(amount: scanResult?.totalAmount ?? 0, currencySymbol: currencySymbol) { amount in
                    scanResult?.totalAmount = amount
                    scanResult?.currencySymbol = currencySymbol
                }
            case .note:
                ReceiptNoteEditor(note: merchant) { note in
                    scanResult?.merchantName = note
                }
            case .date:
                TransactionDatePickerSheet(selectedDate: reviewedDate)
            case .category:
                CategoryPickerDrawer(selectedCategoryId: reviewedCategoryID,
                    currentType: scanResult?.transactionType ?? .expense,
                    categories: categories,
                    typeSelection: reviewedTransactionType,
                    onCreateCategory: categoryCreation == nil ? nil : {
                        pendingCategoryCreation = true
                        activeField = nil
                    })
            case .account:
                ReceiptAccountPicker(selectedAccountId: reviewedAccountID,
                    title: "Select account", accounts: accounts, balances: balances, currencySymbol: currencySymbol)
            case .createCategory:
                if let categoryCreation {
                    categoryCreation(scanResult?.transactionType ?? .expense) { category in
                        scanResult?.transactionType = category.type
                        scanResult?.suggestedCategoryId = category.id
                    }
                }
            }
        }
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.height(570), .large])
        .presentationDragIndicator(.hidden)
        .modifier(SpendySheetAppearance())
        .alert(showCurrencyNotice ? "Different currency detected" : "Could not add receipt",
               isPresented: Binding(get: { showCurrencyNotice || addError != nil }, set: {
                   if !$0 { showCurrencyNotice = false; addError = nil }
               })) {
            Button("OK", role: .cancel) { showCurrencyNotice = false; addError = nil }
        } message: {
            if showCurrencyNotice, let detected = scanResult?.detectedCurrencySymbol {
                Text("This receipt appears to use \(detected). Spendy uses \(currencySymbol). Change the app currency in Spendy Settings if needed. The amount hasn’t been converted.")
            } else {
                Text(addError ?? "")
            }
        }
        .task { await processImages() }
    }

    private var addTransactionButton: some View {
        Button(action: addResult) {
            Label("Add transaction", systemImage: "plus")
                .font(.headline)
                .foregroundStyle(SpendyColors.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonSizing(.flexible)
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .disabled(!canAdd)
        .accessibilityLabel("Add scanned transaction")
        .accessibilityIdentifier("add-scanned-receipt")
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private var topActionBar: some View {
        GlassEffectContainer(spacing: 10) {
            ZStack {
                Text(isScanning ? "Scan receipt" : "Review receipt")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(SpendyColors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 60)
                    .accessibilityIdentifier("receipt-review-title")

                HStack {
                    GlassCircleButton(icon: SFIcons.close, size: 44, iconSize: 16, iconWeight: .bold,
                        foregroundColor: SpendyColors.textPrimary, haptic: .selection,
                        accessibilityLabel: "Close", morphID: "closeButton", namespace: sheetNamespace) { if let onClose { onClose() } else { dismiss() } }
                    Spacer(minLength: 0)
                    if scanResult != nil {
                        HStack(spacing: 10) {
                            GlassCircleButton(icon: SFIcons.edit, size: 44, iconSize: 16, iconWeight: .bold,
                                foregroundColor: SpendyColors.textPrimary, haptic: .selection,
                                accessibilityLabel: "Edit receipt", morphID: "editReceipt", namespace: sheetNamespace,
                                action: editResult)
                                .disabled(isFinishing)
                                .accessibilityIdentifier("edit-scanned-receipt")

                        }
                    }
                }
            }
        }
    }

    private var loadingView: some View {
        VStack(spacing: 14) {
            if let image = images.first {
                scanPreview(image)
                    .accessibilityHidden(true)
            }
            ProgressView()
                .tint(SpendyColors.textPrimary)
                .accessibilityHidden(true)
            if isUsingAppleIntelligence {
                intelligenceLabel("Using Apple Intelligence", animated: true)
                    .accessibilityIdentifier("receipt-intelligence-processing")
            } else {
                Text("Reading receipt")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(SpendyColors.textPrimary)
            }
            Text(isUsingAppleIntelligence ? "Checking the amount on your device" : "Finding the details on your device")
                .font(.subheadline)
                .foregroundStyle(SpendyColors.textSecondary)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }

    private func scanPreview(_ image: UIImage) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16)
        return Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .overlay {
                if !reduceMotion {
                    GeometryReader { proxy in
                        let bandHeight: CGFloat = 36
                        LinearGradient(colors: [.clear, .white.opacity(0.5), .clear],
                            startPoint: .top, endPoint: .bottom)
                            .frame(height: bandHeight)
                            .phaseAnimator([false, true]) { band, atBottom in
                                band.offset(y: atBottom ? proxy.size.height : -bandHeight)
                            } animation: { _ in
                                .easeInOut(duration: 1.35)
                            }
                    }
                }
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(.primary.opacity(0.12)) }
            .frame(maxWidth: 190, maxHeight: dynamicTypeSize.isAccessibilitySize ? 100 : 222)
    }

    private func intelligenceLabel(_ title: String, animated: Bool) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "sparkles")
                .foregroundStyle(SpendyColors.textPrimary)
                .accessibilityHidden(true)
            ShinyText(text: title, font: .subheadline.weight(.semibold),
                color: SpendyColors.textPrimary.opacity(0.85), shineColor: SpendyColors.textPrimary,
                speed: 1.8, delay: 7, disabled: !animated || reduceMotion || contrast == .increased,
                alignment: .center)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
    }

    private func reportView(_ result: ReceiptScanResult) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                heroSection(result)
                    .padding(.top, 4)
                    .padding(.bottom, 6)

                detailsCard(result)

                if let guidance = reviewGuidance(result) {
                    Label(guidance, systemImage: "exclamationmark.circle")
                        .font(.footnote)
                        .foregroundStyle(SpendyColors.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if !result.lineItems.isEmpty && result.receiptType != .paymentScreenshot {
                    recognizedItemsCard(result)
                }
                if let image = result.originalImage {
                    DisclosureGroup("Receipt image") {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .padding(.top, 12)
                            .accessibilityLabel("Original receipt image")
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(SpendyColors.textSecondary)
                    .padding(16)
                    .background(SpendySheetCardFill(), in: RoundedRectangle(cornerRadius: 18))
                    .accessibilityIdentifier("receipt-review-image")
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .accessibilityIdentifier("receipt-review-scroll")
    }

    private func heroSection(_ result: ReceiptScanResult) -> some View {
        VStack(spacing: 14) {
            SpendyIconBadge(
                sfSymbol: category?.sfSymbol ?? "doc.text",
                color: SpendyColors.textPrimary,
                size: .large,
                style: .circle,
                monogramName: category?.label ?? "Receipt"
            )

            Text(result.totalAmount > 0
                 ? result.totalAmount.formattedCurrency(symbol: result.currencySymbol)
                 : "Amount not found")
                .font(.system(size: 38, weight: .bold, design: .default))
                .monospacedDigit()
                .foregroundStyle(result.totalAmount > 0 ? SpendyColors.textPrimary : SpendyColors.textSecondary)

            if result.wasAssistedByAppleIntelligence {
                intelligenceLabel("Assisted by Apple Intelligence", animated: false)
                    .accessibilityIdentifier("receipt-intelligence-result")
            } else if isUsingAppleIntelligence && result.totalAmount == 0 {
                Text("Apple Intelligence couldn’t identify the amount. Check it manually.")
                    .font(.footnote)
                    .foregroundStyle(SpendyColors.textSecondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var reviewedTransactionType: Binding<TransactionType> {
        Binding(get: { scanResult?.transactionType ?? .expense }, set: { type in
            guard scanResult?.transactionType != type else { return }
            scanResult?.transactionType = type
            scanResult?.suggestedCategoryId = nil
        })
    }

    private var reviewedCategoryID: Binding<String> {
        Binding(get: { category?.id ?? "" }, set: { scanResult?.suggestedCategoryId = $0 })
    }

    private var reviewedAccountID: Binding<String> {
        Binding(get: { account?.id ?? "" }, set: { scanResult?.suggestedAccountId = $0 })
    }

    private var reviewedDate: Binding<Date> {
        Binding(get: { scanResult?.date ?? Date() }, set: { date in
            scanResult?.date = date
            scanResult?.hasDetectedDate = true
        })
    }

    private func detailsCard(_ result: ReceiptScanResult) -> some View {
        VStack(spacing: 0) {
            editableDetailRow(.note, label: "Note", valueDescription: merchant.isEmpty ? "Optional" : merchant) {
                Text(merchant.isEmpty ? "Optional" : merchant)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(merchant.isEmpty ? SpendyColors.textSecondary : SpendyColors.textPrimary)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
            }
            cardDivider
            editableDetailRow(.date, label: "Date", valueDescription: result.hasDetectedDate ? result.date.formatted(date: .abbreviated, time: .omitted) : "Choose date") {
                Text(result.hasDetectedDate ? result.date.formatted(date: .abbreviated, time: .omitted) : "Choose date")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(SpendyColors.textPrimary)
                    .multilineTextAlignment(.trailing)
            }
            cardDivider
            editableDetailRow(.category, label: "Category", valueDescription: category?.label ?? "Uncategorized") {
                entityValue(
                    symbol: category?.sfSymbol ?? "questionmark",
                    color: SpendyColors.textPrimary,
                    name: category?.label ?? "Uncategorized",
                    isCircle: true
                )
            }
            cardDivider
            editableDetailRow(.account, label: "Account", valueDescription: account?.label ?? "Choose account") {
                entityValue(
                    symbol: account?.sfSymbol ?? account?.type.defaultSymbol ?? "building.columns.fill",
                    color: SpendyColors.textPrimary,
                    name: account?.label ?? "Choose account"
                )
            }
        }
        .padding(.horizontal, 18)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(SpendySheetCardFill())
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(SpendyColors.separator, lineWidth: 0.8)
                }
        }
    }

    private func recognizedItemsCard(_ result: ReceiptScanResult) -> some View {
        DisclosureGroup("Recognized items (\(result.lineItems.count))") {
            VStack(spacing: 0) {
                ForEach(result.lineItems) { item in
                    HStack {
                        Text(item.name)
                            .lineLimit(2)
                        Spacer(minLength: 8)
                        Text(item.amount.formattedCurrency(symbol: result.currencySymbol, decimals: 2))
                            .monospacedDigit()
                    }
                    .font(.subheadline)
                    .foregroundStyle(SpendyColors.textSecondary)
                    .padding(.vertical, 9)
                }
            }
            .padding(.top, 8)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(SpendyColors.textPrimary)
        .padding(18)
        .background(SpendySheetCardFill(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var cardDivider: some View {
        Divider().background(SpendyColors.separator)
    }

    private func editableDetailRow<Value: View>(_ field: ReceiptReviewField, label: String,
        valueDescription: String, @ViewBuilder value: () -> Value) -> some View {
        Button {
            HapticsManager.shared.trigger(.selection)
            activeField = field
        } label: {
            HStack(alignment: .center, spacing: 10) {
                Text(label)
                    .font(.body.weight(.medium))
                    .foregroundStyle(SpendyColors.textSecondary)
                Spacer(minLength: 12)
                value()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(SpendyColors.textTertiary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isFinishing)
        .accessibilityLabel("Edit \(label.lowercased())")
        .accessibilityValue(valueDescription)
        .accessibilityIdentifier("receipt-review-\(field.rawValue)")
    }

    private func entityValue(symbol: String, color: Color, name: String, isCircle: Bool = false) -> some View {
        HStack(spacing: 8) {
            SpendyIconBadge(
                sfSymbol: symbol,
                color: color,
                size: .small,
                style: isCircle ? .circle : .rounded(),
                monogramName: name
            )
            Text(name)
                .font(.body.weight(.semibold))
                .foregroundStyle(SpendyColors.textPrimary)
                .lineLimit(1)
        }
    }

    private func reviewGuidance(_ result: ReceiptScanResult) -> String? {
        if result.rawRecognizedText.isEmpty { return "We couldn’t read this photo. Choose the details below and tap Edit to enter the amount." }
        if result.paymentStatus == .pending { return "Payment is pending. Confirm it completed before recording it." }
        if result.paymentStatus == .failed { return "This payment failed. It hasn’t been added to your spending." }
        if result.currencySymbol != currencySymbol { return "Receipt shows \(result.currencySymbol). Tap Edit to check the amount in \(currencySymbol)." }
        if result.totalAmount == 0 { return "The amount needs checking. Tap Edit to enter it." }
        if !result.hasDetectedDate { return "The date wasn’t clear. Tap Date to choose it before adding." }
        if account == nil { return "Choose an account below before adding." }
        if merchant.isEmpty && category == nil { return "Note and category are optional — save now and categorize later." }
        if category == nil { return "No category selected. It will be saved as Uncategorized." }
        if merchant.isEmpty { return "Note is optional. You can add it now." }
        return nil
    }

    private func reviewedResult() -> ReceiptScanResult? {
        guard var result = scanResult else { return nil }
        result.merchantName = merchant
        result.suggestedCategoryId = category?.id
        result.suggestedAccountId = account?.id
        return result
    }

    private func editResult() {
        guard !isFinishing, let result = reviewedResult() else { return }
        guard let onEditResult else { activeField = .amount; return }
        isFinishing = true
        onEditResult(result)
        dismiss()
    }

    private func addResult() {
        guard canAdd, let result = reviewedResult() else { return }
        isFinishing = true
        do {
            try onAddResult(result)
            dismiss()
        } catch {
            isFinishing = false
            addError = error.localizedDescription
        }
    }

    private func processImages() async {
        guard scanResult == nil else { return }
        var result: ReceiptScanResult
        if let sharedText {
            result = await ReceiptScannerEngine.shared.scanText(sharedText, categories: categories,
                accounts: accounts, defaultCurrencySymbol: currencySymbol)
        } else {
            result = await ReceiptScannerEngine.shared.scanImages(
                images,
                categories: categories,
                accounts: accounts,
                defaultCurrencySymbol: currencySymbol,
                allowsIntelligence: allowsIntelligence,
                onIntelligenceStarted: { isUsingAppleIntelligence = true }
            )
        }
        guard !Task.isCancelled else { return }
        if let previous = previousCategory?(result) {
            result.suggestedCategoryId = previous
        }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) {
            scanResult = result
            isScanning = false
        }
        showCurrencyNotice = result.detectedCurrencySymbol.map { $0 != currencySymbol } ?? false
    }
}
