import SwiftUI

enum SpendyAdaptiveLayout {
    enum Home: Equatable { case compact, portrait, arranged }

    static func home(size: CGSize, regularWidth: Bool, activeFold: Bool = false) -> Home {
        if usesColumns(size: size) { return .arranged }
        guard regularWidth && size.width >= 600 else { return .compact }
        return activeFold ? .arranged : .portrait
    }

    /// Reserve the header, three recent rows, and dock clearance before positioning the card.
    static func activityRestingOffset(totalHeight: CGFloat, bottomInset: CGFloat, summaryHeight: CGFloat = 0) -> CGFloat {
        let cardHeight: CGFloat = 72 + 3 * 60 + 42 + 56 + bottomInset
        let standardOffset = max(0, totalHeight - cardHeight)
        guard totalHeight > 850, summaryHeight > 0 else { return standardOffset }
        return min(standardOffset, max(0, summaryHeight + 16))
    }

    static func usesColumns(size: CGSize) -> Bool {
        size.width >= 760 && size.height >= 300 && size.width > size.height * 1.1
    }

    static func usesTabletPanes(in geometry: GeometryProxy) -> Bool {
        usesWidePanes(size: geometry.size, activeFold: hasActiveFold(in: geometry))
    }

    static func usesWidePanes(size: CGSize, activeFold: Bool = false) -> Bool {
        activeFold || (size.width >= 740 && size.height >= 430)
    }

    static func hasActiveFold(in geometry: GeometryProxy) -> Bool {
        if #available(iOS 27.1, *) {
            return geometry.reservedRegions(kind: .division).contains { $0.isActive }
        }
        return false
    }
}
