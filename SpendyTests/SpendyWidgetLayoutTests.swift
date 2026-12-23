import SwiftUI
import WidgetKit
import XCTest
@testable import Spendy

final class SpendyWidgetLayoutTests: XCTestCase {
    @MainActor
    func testBudgetLayoutsAcrossSizesAndAppearances() throws {
        let sizes: [(WidgetFamily, CGSize, String)] = [
            (.systemSmall, CGSize(width: 158, height: 158), "Small"),
            (.systemMedium, CGSize(width: 338, height: 158), "Medium"),
            (.systemLarge, CGSize(width: 338, height: 354), "Large"),
            (.systemExtraLarge, CGSize(width: 720, height: 354), "XL")
        ]
        let states: [(String, SpendyWidgetSnapshot)] = [
            ("Remaining", SpendyWidgetSnapshot(currencySymbol: "₹", currencyCode: "INR",
                remainingBudget: 18_523, budgetTotal: 30_000, budgetProgress: 0.38, daysLeft: 13)),
            ("Exceeded", SpendyWidgetSnapshot(currencySymbol: "₹", currencyCode: "INR",
                budgetTotal: 30_000, budgetProgress: 1.2, budgetOverage: 6_000, daysLeft: 1)),
            ("Large amount", SpendyWidgetSnapshot(currencySymbol: "CHF", currencyCode: "CHF",
                remainingBudget: 9_999_999, budgetTotal: 10_000_000, budgetProgress: 0.01, daysLeft: 30)),
            ("Empty", SpendyWidgetSnapshot())
        ]
        for (family, size, name) in sizes {
            for scheme in [ColorScheme.light, .dark] {
                for (state, snapshot) in states {
                    let view = SpendyBudgetWidgetView(snapshot: snapshot, previewFamily: family)
                        .environment(\.spendyWidgetGlassPreview, true)
                        .environment(\.colorScheme, scheme)
                        .frame(width: size.width, height: size.height)
                        .background(scheme == .dark ? Color.black : .white)
                    let renderer = ImageRenderer(content: view)
                    renderer.scale = 2
                    let image = try XCTUnwrap(renderer.uiImage)
                    XCTAssertEqual(image.size, size)
                    let attachment = XCTAttachment(image: image)
                    attachment.name = "Budget \(name) \(scheme) \(state)"
                    attachment.lifetime = .keepAlways
                    add(attachment)
                }
            }
        }
    }
    @MainActor
    func testOtherWidgetLayouts() throws {
        let preview = SpendyWidgetSnapshot.preview
        let longAmounts = SpendyWidgetSnapshot(currencySymbol: "CHF", currencyCode: "CHF",
            todayTotal: 9_999_999, monthTotal: 9_999_999,
            weeklySpending: preview.weeklySpending,
            topCategories: preview.topCategories, categorySpending: preview.categorySpending,
            subscriptions: preview.subscriptions)
        for (state, snapshot) in [("Normal", preview), ("Long amount", longAmounts)] {
            for scheme in [ColorScheme.light, .dark] {
                var widgets: [(String, AnyView, CGSize)] = []
                for family in [WidgetFamily.systemSmall, .systemMedium] {
                    let size = CGSize(width: family == .systemSmall ? 158 : 338, height: 158)
                    let suffix = family == .systemSmall ? "Small" : "Medium"
                    widgets.append(("Actions \(suffix)", AnyView(SpendyQuickActionsWidgetView(snapshot: snapshot, previewFamily: family)), size))
                    widgets.append(("Subscriptions \(suffix)", AnyView(SpendySubscriptionsWidgetView(snapshot: snapshot, previewFamily: family)), size))
                    widgets.append(("Pulse \(suffix)", AnyView(SpendyWeekWidgetView(snapshot: snapshot, previewFamily: family)), size))
                }
                widgets.append(("Today Small", AnyView(SpendySmallWidgetView(snapshot: snapshot)), CGSize(width: 158, height: 158)))
                widgets.append(("Today Medium", AnyView(SpendyMediumWeekWidgetView(snapshot: snapshot)), CGSize(width: 338, height: 158)))
                widgets.append(("Categories Medium", AnyView(SpendyMediumCategoriesWidgetView(previewFamily: .systemMedium, snapshot: snapshot)), CGSize(width: 338, height: 158)))
                for family in [WidgetFamily.systemLarge, .systemExtraLarge] {
                    let size = CGSize(width: family == .systemLarge ? 338 : 720, height: 354)
                    let suffix = family == .systemLarge ? "Large" : "XL"
                    widgets.append(("Overview \(suffix)", AnyView(SpendyLargeOverviewWidgetView(snapshot: snapshot, previewFamily: family)), size))
                    widgets.append(("Pulse \(suffix)", AnyView(SpendyWeekWidgetView(snapshot: snapshot, previewFamily: family)), size))
                }
                for (name, content, size) in widgets {
                    let view = content
                        .environment(\.spendyWidgetGlassPreview, true)
                        .environment(\.colorScheme, scheme)
                        .frame(width: size.width, height: size.height)
                        .background(scheme == .dark ? Color.black : .white)
                    let renderer = ImageRenderer(content: view)
                    renderer.scale = 2
                    let image = try XCTUnwrap(renderer.uiImage)
                    XCTAssertEqual(image.size, size)
                    let attachment = XCTAttachment(image: image)
                    attachment.name = "\(name) \(scheme) \(state)"
                    attachment.lifetime = .keepAlways
                    add(attachment)
                }
            }
        }
    }

}
