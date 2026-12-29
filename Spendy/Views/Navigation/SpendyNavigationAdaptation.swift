import SwiftUI

extension EnvironmentValues {
    @Entry var spendyUsesSystemNavigation = false
    @Entry var spendyUsesPortraitDock = false
    @Entry var spendyFloatsHomeDock = false
}

struct SpendySystemNavigationPreference: PreferenceKey {
    enum Placement: Int {
        case compact, regular, vertical
    }

    static let defaultValue: Placement = .compact

    static func reduce(value: inout Placement, nextValue: () -> Placement) {
        let next = nextValue()
        if next.rawValue > value.rawValue { value = next }
    }
}

/// Read inside each navigation destination, where the system supplies bar geometry.
struct SpendyNavigationAdaptation: ViewModifier {
    var hidesTabBar = false
    @Environment(\.spendyUsesSystemNavigation) private var usesSystemNavigation
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    func body(content: Content) -> some View {
        Group {
            if #available(iOS 27.1, *) {
                content.modifier(SpendyVerticalNavigationAdaptation())
            } else {
                content.preference(key: SpendySystemNavigationPreference.self,
                                   value: horizontalSizeClass == .regular ? .regular : .compact)
            }
        }
        // Bar preferences must originate inside the tab's navigation content.
        // Applying this to TabView itself leaves its native bar visible on iPhone.
        .toolbarVisibility(usesSystemNavigation && !hidesTabBar ? .automatic : .hidden, for: .tabBar)
    }
}

@available(iOS 27.1, *)
private struct SpendyVerticalNavigationAdaptation: ViewModifier {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.toolbarVerticalEdge) private var verticalEdge

    func body(content: Content) -> some View {
        let placement: SpendySystemNavigationPreference.Placement = if verticalEdge != nil {
            .vertical
        } else {
            horizontalSizeClass == .regular ? .regular : .compact
        }
        content.preference(key: SpendySystemNavigationPreference.self, value: placement)
    }
}
