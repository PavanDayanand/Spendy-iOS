import SwiftUI

/// System arrangements avoid the active fold; older OS versions retain two columns.
struct SpendyAdaptiveColumns<Primary: View, Secondary: View>: View {
    var allowsVertical = false
    @ViewBuilder var primary: () -> Primary
    @ViewBuilder var secondary: () -> Secondary

    var body: some View {
        if #available(iOS 27.1, *) {
            ArrangementView(primary: primary, secondary: secondary)
                .arrangementViewStyle(.split.axes(allowsVertical ? Axis.Set.horizontal.union(.vertical) : Axis.Set.horizontal))
        } else {
            GeometryReader { geometry in
                let layout = allowsVertical && geometry.size.height > geometry.size.width
                    ? AnyLayout(VStackLayout(spacing: 20))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: 20))
                layout {
                    primary().frame(maxWidth: .infinity, maxHeight: .infinity)
                    secondary().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }
}

/// Keep a physical fold clear. On an uninterrupted display, give the larger task more room.
struct SpendyTabletColumns<Primary: View, Secondary: View>: View {
    var primaryFraction: CGFloat = 0.44
    @ViewBuilder var primary: () -> Primary
    @ViewBuilder var secondary: () -> Secondary

    var body: some View {
        GeometryReader { geometry in
            if SpendyAdaptiveLayout.hasActiveFold(in: geometry) {
                SpendyAdaptiveColumns(allowsVertical: true, primary: primary, secondary: secondary)
            } else {
                let gap: CGFloat = 12
                let available = max(0, geometry.size.width - gap)
                let minimum = min(320, available / 2)
                let primaryWidth = min(available - minimum, max(minimum, available * primaryFraction))
                HStack(alignment: .top, spacing: gap) {
                    primary().frame(width: primaryWidth)
                    secondary().frame(width: available - primaryWidth)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

/// Each pane can scroll independently within the available window.
struct SpendyScrollableColumns<Primary: View, Secondary: View>: View {
    var primaryFraction: CGFloat = 0.44
    var primaryScrollIdentifier: String? = nil
    @ViewBuilder var primary: () -> Primary
    @ViewBuilder var secondary: () -> Secondary

    var body: some View {
        SpendyTabletColumns(primaryFraction: primaryFraction) {
            if let primaryScrollIdentifier {
                pane(content: primary).accessibilityIdentifier(primaryScrollIdentifier)
            } else {
                pane(content: primary)
            }
        } secondary: {
            pane(content: secondary)
        }
    }

    private func pane<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12, content: content)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(12)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
    }
}
