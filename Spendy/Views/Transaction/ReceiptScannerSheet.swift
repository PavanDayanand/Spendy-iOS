import SwiftUI

/// Home and Add Transaction supply live app data to the shared receipt review.
struct ReceiptScannerSheet: View {
    @Environment(ExpenseStore.self) private var store
    var images: [UIImage]
    var initialAccountId: String?
    var initialCategoryId: String?
    var onEditResult: (ReceiptScanResult) -> Void
    var onAddResult: (ReceiptScanResult) -> Void

    var body: some View {
        ReceiptReviewView(images: images, categories: store.categories, accounts: store.accounts,
            currencySymbol: store.currencySymbol,
            balances: Dictionary(uniqueKeysWithValues: store.accounts.map { ($0.id, store.balance(for: $0.id)) }),
            categoryCreation: { type, created in
                AnyView(AddCategorySheet(defaultType: type, onCreated: created))
            },
            initialAccountId: initialAccountId, initialCategoryId: initialCategoryId,
            previousCategory: { result in
                ReceiptCategoryMatcher.previousCategoryID(merchant: result.merchantName, type: result.transactionType,
                    transactions: store.transactions, categories: store.categories)
            },
            onEditResult: onEditResult, onAddResult: onAddResult)
    }
}


/// Keeps capture and review inside the same presented sheet.
struct ReceiptCameraFlow<Review: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var capturedImage: UIImage?

    var onCancel: () -> Void
    var onChoosePhoto: () -> Void
    @ViewBuilder var review: (UIImage) -> Review

    var body: some View {
        ZStack {
            if let capturedImage {
                review(capturedImage)
                    .transition(.opacity)
            } else {
                ReceiptCameraCaptureView { image in
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                        capturedImage = image
                    }
                } onCancel: {
                    onCancel()
                } onChoosePhoto: {
                    onChoosePhoto()
                }
                .presentationDetents([.fraction(0.72)])
                .presentationBackground(.clear)
                .transition(.opacity)
            }
        }
        .presentationDragIndicator(.hidden)
    }
}
