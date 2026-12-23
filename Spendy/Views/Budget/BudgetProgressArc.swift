import SwiftUI

/// A 280-degree budget arc, starting at the lower left and filling clockwise.
struct BudgetProgressArc: View {
    let progress: Double?
    var lineWidth: CGFloat = 24
    var animatesOnAppear = false
    @State private var hasAppeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var displayedProgress: Double? {
        progress.map { animatesOnAppear && !hasAppeared && !reduceMotion ? 0 : $0 }
    }
    private var fraction: Double { min(max(displayedProgress ?? 0, 0), 1) }
    private var tint: Color {
        (progress ?? 0) > 1 ? SpendyColors.warningOrange : SpendyColors.textPrimary
    }

    var body: some View {
        SpendyBudgetArcDrawing(progress: displayedProgress, lineWidth: lineWidth, tint: tint,
            track: SpendyColors.textPrimary.opacity(0.09))
            .animation(reduceMotion ? nil : .easeOut(duration: animatesOnAppear ? 0.9 : 0.45), value: fraction)
            .onAppear { hasAppeared = true }
            .onDisappear { hasAppeared = false }
            .accessibilityHidden(true)
    }
}
