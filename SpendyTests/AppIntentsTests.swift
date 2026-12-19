import XCTest
@testable import Spendy

final class AppIntentsTests: XCTestCase {
    private func manager() -> WidgetDataManager {
        let suite = "intent-tests-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        return WidgetDataManager(defaults: defaults, containerURL: nil, reloadTimelines: {})
    }

    func testAccountAndSubscriptionRecordsPersistWithOptionalFields() throws {
        let manager = manager()
        let accounts = [
            WidgetAccountRecord(id: "bank", name: "HDFC Bank", sfSymbol: "building.columns", colorHex: "#000000", order: 0, balance: 12500, accountType: "bank"),
            WidgetAccountRecord(id: "cash", name: "Cash", sfSymbol: "banknote", colorHex: "#000000", order: 1)
        ]
        manager.saveAccounts(accounts)
        let loadedAccounts = manager.loadAccounts()
        XCTAssertEqual(loadedAccounts.count, 2)
        XCTAssertEqual(loadedAccounts[0].balance, 12500)
        XCTAssertEqual(loadedAccounts[0].accountType, "bank")
        XCTAssertNil(loadedAccounts[1].balance)

        let renewal = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded() + 86_400 * 2)
        let subscriptions = [
            WidgetSubscriptionRecord(
                id: "music",
                name: "Apple Music",
                amount: 99,
                cycle: "Monthly",
                renewalDate: renewal,
                sfSymbol: "music.note",
                colorHex: "#000000",
                isTrial: false,
                isPaused: false,
                isCancelled: false
            )
        ]
        manager.saveSubscriptions(subscriptions)
        let loadedSubs = manager.loadSubscriptions()
        XCTAssertEqual(loadedSubs.count, 1)
        XCTAssertEqual(loadedSubs[0].name, "Apple Music")
        XCTAssertEqual(loadedSubs[0].amount, 99)
    }

    func testLoggedTransactionUsesCustomAccountDateAndNote() {
        let manager = manager()
        let customDate = Date(timeIntervalSince1970: 1_797_500_000)
        manager.saveSnapshot(SpendyWidgetSnapshot(defaultAccountId: "cash"))
        manager.recordLoggedTransaction(
            amount: 340,
            isExpense: true,
            categoryId: "coffee",
            categoryName: "Coffee",
            categorySymbol: "cup.and.saucer",
            categoryColorHex: "#000000",
            accountId: "bank",
            date: customDate,
            note: "Blue Tokai"
        )
        let pending = manager.loadPendingTransactions()
        XCTAssertEqual(pending.count, 1)
        XCTAssertEqual(pending[0].accountId, "bank")
        XCTAssertEqual(pending[0].title, "Blue Tokai")
        XCTAssertEqual(pending[0].notes, "Blue Tokai")
        XCTAssertEqual(pending[0].date, customDate)
    }

    func testDueDescriptionFormatsRelativeWindows() {
        let now = Date(timeIntervalSince1970: 1_797_500_000)
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
        let threeDays = calendar.date(byAdding: .day, value: 3, to: today)!

        XCTAssertEqual(SpendyIntentLogic.dueDescription(for: yesterday, isTrial: false, isPaused: false, isCancelled: false, now: now), "overdue")
        XCTAssertEqual(SpendyIntentLogic.dueDescription(for: today, isTrial: false, isPaused: false, isCancelled: false, now: now), "due today")
        XCTAssertEqual(SpendyIntentLogic.dueDescription(for: tomorrow, isTrial: true, isPaused: false, isCancelled: false, now: now), "Trial ends due tomorrow")
        XCTAssertEqual(SpendyIntentLogic.dueDescription(for: threeDays, isTrial: false, isPaused: false, isCancelled: false, now: now), "in 3 days")
        XCTAssertEqual(SpendyIntentLogic.dueDescription(for: threeDays, isTrial: false, isPaused: true, isCancelled: false, now: now), "Paused")
    }
}
