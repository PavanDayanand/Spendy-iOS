//
//  SpendyStatusPillOverlay.swift
//  Spendy
//
//  Floating top Liquid Glass status pill inspired by X's live capsule pill.
//  Supports swipe-up to dismiss, tap to dismiss, overlapping icon badges, and Reduce Motion.
//

import SwiftUI

struct SpendyStatusPillOverlay: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var pillCenter = SpendyStatusPillCenter.shared
    @State private var dragOffset: CGFloat = 0

    private let badgeSize: CGFloat = 34
    private let pillHeight: CGFloat = 56
    private let dismissDragThreshold: CGFloat = -24
    private let dismissPredictedThreshold: CGFloat = -44

    var body: some View {
        ZStack(alignment: .top) {
            if let pill = pillCenter.current {
                pillView(pill)
                    .id(pill.id)
                    .offset(y: dragOffset)
                    .gesture(dismissGesture)
                    .onTapGesture {
                        HapticsManager.shared.trigger(.light)
                        pillCenter.dismiss()
                    }
                    .transition(pillTransition)
                    .padding(.top, 20)
                    .padding(.horizontal, AppSpacing.md)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(pill.accessibilitySummary)
                    .accessibilityHint("Swipe up or tap to dismiss")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction(named: "Dismiss") {
                        pillCenter.dismiss()
                    }
                    .onAppear { dragOffset = 0 }
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.34, dampingFraction: 0.78), value: pillCenter.current)
        .zIndex(999)
    }

    private func pillView(_ pill: SpendyStatusPill) -> some View {
        HStack(spacing: 11) {
            iconCluster(pill.icons)

            HStack(spacing: 8) {
                Text(pill.title)
                    .font(.system(.callout, design: .default, weight: .semibold))
                    .foregroundStyle(SpendyColors.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if let amountText = pill.amountText, !amountText.isEmpty {
                    Text(amountText)
                        .font(.system(.callout, design: .rounded, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(SpendyColors.textSecondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
        .padding(.leading, 11)
        .padding(.trailing, 20)
        .frame(height: pillHeight)
        .nativeLiquidGlassCapsule(isInteractive: true)
        .shadow(
            color: Color.black.opacity(colorScheme == .dark ? 0.38 : 0.14),
            radius: colorScheme == .dark ? 16 : 18,
            y: 8
        )
        .contentShape(Capsule())
    }

    @ViewBuilder
    private func iconCluster(_ icons: [SpendyStatusPillIcon]) -> some View {
        let visible = Array(icons.prefix(3))
        if visible.count <= 1, let icon = visible.first {
            singleCircleBadge(icon, cutoutBorder: false)
        } else {
            let step: CGFloat = 20
            ZStack(alignment: .leading) {
                ForEach(Array(visible.enumerated()), id: \.offset) { index, icon in
                    singleCircleBadge(icon, cutoutBorder: true)
                        .offset(x: CGFloat(index) * step)
                        .zIndex(Double(visible.count - index))
                }
            }
            .frame(width: badgeSize + CGFloat(visible.count - 1) * step, height: badgeSize, alignment: .leading)
        }
    }

    private func singleCircleBadge(_ icon: SpendyStatusPillIcon, cutoutBorder: Bool) -> some View {
        ZStack {
            Circle()
                .fill(SpendyColors.textPrimary)
                .overlay {
                    if cutoutBorder {
                        Circle()
                            .stroke(
                                colorScheme == .dark ? Color.black.opacity(0.88) : Color.white,
                                lineWidth: 2
                            )
                    }
                }

            SpendyGlyph(
                symbol: icon.symbol,
                name: icon.monogramName,
                font: .system(size: 15, weight: .bold)
            )
            .foregroundStyle(SpendyColors.inverseText)
        }
        .frame(width: badgeSize, height: badgeSize)
    }

    private var dismissGesture: some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { value in
                pillCenter.pauseAutoDismiss()
                let dy = value.translation.height
                if dy < 0 {
                    dragOffset = dy
                } else {
                    // Subtle rubber-band resistance if pulled downward
                    dragOffset = dy * 0.22
                }
            }
            .onEnded { value in
                let shouldDismiss = value.translation.height < dismissDragThreshold
                    || value.predictedEndTranslation.height < dismissPredictedThreshold
                if shouldDismiss {
                    HapticsManager.shared.trigger(.light)
                    pillCenter.dismiss()
                } else {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                        dragOffset = 0
                    }
                    pillCenter.resumeAutoDismiss()
                }
            }
    }

    private var pillTransition: AnyTransition {
        if reduceMotion {
            return .opacity
        }
        return .asymmetric(
            insertion: .move(edge: .top).combined(with: .opacity).combined(with: .scale(scale: 0.88)),
            removal: .move(edge: .top).combined(with: .opacity).combined(with: .scale(scale: 0.92))
        )
    }
}
