import XCTest

/// These checks exercise resizing and native navigation, not a simulated Duo hinge.
final class AdaptiveLayoutUITests: XCTestCase {
    @MainActor private func launch(systemNavigation: Bool = false, landscape: Bool = false) -> XCUIApplication {
        XCUIDevice.shared.orientation = landscape ? .landscapeLeft : .portrait
        let app = XCUIApplication()
        app.launchEnvironment["SPENDY_UI_TEST_MODE"] = "charts"
        app.launchEnvironment["SPENDY_DISABLE_INSIGHT_ROTATION"] = "1"
        app.launchEnvironment["SPENDY_UI_TEST_RECEIPT_INTRO"] = "seen"
        if systemNavigation { app.launchEnvironment["SPENDY_UI_TEST_SYSTEM_NAVIGATION"] = "1" }
        app.launch()
        XCTAssertTrue(app.buttons["home-profile"].waitForExistence(timeout: 15))
        return app
    }

    @MainActor func testTransactionNoteStaysInFormAndSaves() {
        continueAfterFailure = false
        let app = launch(systemNavigation: true)
        if !app.buttons["Add Transaction"].isHittable { app.buttons["More"].tap() }
        app.buttons["Add Transaction"].tap()
        let five = app.buttons["5"]
        for _ in 0..<5 {
            if five.isHittable { break }
            app.swipeUp()
        }
        five.tap()
        app.buttons["Add Note"].tap()
        let field = app.descendants(matching: .any).matching(identifier: "transaction-note-input").firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        let amount = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Amount,")).firstMatch
        capture(app, "Note entry context")
        XCTAssertTrue(amount.exists, "The amount must remain in the form while entering a note.")
        XCTAssertTrue(app.buttons["Expense"].exists)
        XCTAssertTrue(app.buttons["transaction-note-done"].isHittable)
        field.tap()
        field.typeText("Inline note check")
        capture(app, "Note in transaction form above keyboard")
        app.buttons["transaction-note-done"].tap()
        XCTAssertTrue(app.buttons["Edit Note"].waitForExistence(timeout: 5))
        app.buttons["Edit Note"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "Inline note check")
        app.buttons["transaction-note-done"].tap()
        let save = app.buttons["Save"]
        for _ in 0..<5 {
            if save.isHittable { break }
            app.swipeUp()
        }
        save.tap()
        XCTAssertTrue(app.buttons["home-profile"].waitForExistence(timeout: 5))
        let saved = app.staticTexts["Inline note check"]
        for _ in 0..<5 {
            if saved.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(saved.exists, "The note must be saved with the transaction.")
    }

    @MainActor func testTransferActionFitsAfterScrolling() {
        let app = launch(systemNavigation: true)
        if !app.buttons["Add Transaction"].isHittable { app.buttons["More"].tap() }
        app.buttons["Add Transaction"].tap()
        app.buttons["Transfer"].tap()
        let five = app.buttons["5"]
        for _ in 0..<6 {
            if five.isHittable { break }
            app.swipeUp()
        }
        five.tap()
        let transfer = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Transfer to ")).firstMatch
        XCTAssertTrue(transfer.waitForExistence(timeout: 5))
        for _ in 0..<6 {
            if transfer.isHittable && app.frame.contains(transfer.frame) { break }
            app.swipeUp()
        }
        XCTAssertTrue(transfer.isHittable)
        XCTAssertTrue(app.frame.contains(transfer.frame))
        capture(app, "Transfer action inside the visible viewport")
    }

    @MainActor func testRestoredCameraOpensAndCloses() {
        let app = launch(systemNavigation: true)
        app.open(URL(string: "spendy://scan")!)
        XCTAssertTrue(app.buttons["Close camera"].waitForExistence(timeout: 10))
        capture(app, "Restored camera layout")
        app.buttons["Close camera"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.buttons["home-profile"].waitForExistence(timeout: 5))
    }

    @MainActor func testCompactDockDoesNotRenderNativeTabs() throws {
        continueAfterFailure = false
        let app = launch()
        guard app.frame.width < 600 else { throw XCTSkip("Run the custom dock check on a compact iPhone.") }
        XCTAssertEqual(app.tabBars.count, 0, "The native tab bar must be hidden while the custom dock is active.")
        XCTAssertTrue(app.buttons["Add Transaction"].isHittable)
        capture(app, "Compact Home has only the custom dock")
        app.buttons["Subscriptions"].tap()
        XCTAssertTrue(app.buttons["subscriptions-add"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.tabBars.count, 0, "Switching tabs must not restore the native bar.")
        app.buttons["Home"].tap()
        XCTAssertTrue(app.buttons["home-profile"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.tabBars.count, 0)
    }

    @MainActor func testSystemNavigationKeepsDestinationsAndReceiptActionsReachable() {
        let app = launch(systemNavigation: true)
        XCTAssertFalse(app.buttons["spendy-dock-home"].exists,
                       "Native navigation must not also render the custom dock.")
        XCTAssertTrue(tab("Subscriptions", in: app).waitForExistence(timeout: 5))
        tab("Subscriptions", in: app).tap()
        XCTAssertTrue(app.buttons["subscriptions-add"].waitForExistence(timeout: 5))
        tab("Stats", in: app).tap()
        XCTAssertTrue(app.scrollViews["analytics-scroll"].waitForExistence(timeout: 5))
        tab("Home", in: app).tap()
        XCTAssertTrue(app.buttons["home-profile"].waitForExistence(timeout: 5))
        if !app.buttons["Scan receipt"].isHittable { app.buttons["More"].tap() }
        app.buttons["Scan receipt"].tap()
        XCTAssertTrue(app.buttons["Choose photo"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Scan with camera"].exists)
        if app.buttons["Cancel"].exists { app.buttons["Cancel"].tap() }
        else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.95)).tap() }
        capture(app, "Adaptive native navigation")
    }

    @MainActor func testTransactionDraftSurvivesRotationAndSaveStaysReachable() {
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = launch()
        if !app.buttons["Add Transaction"].isHittable { app.buttons["More"].tap() }
        app.buttons["Add Transaction"].tap()
        let digit = app.buttons["5"]
        XCTAssertTrue(digit.waitForExistence(timeout: 5))
        digit.tap()
        XCTAssertTrue(app.staticTexts["5"].exists)
        if app.frame.width >= 600 {
            XCTAssertGreaterThan(digit.frame.minY, app.staticTexts["5"].firstMatch.frame.maxY,
                                 "Portrait entry should keep the amount above the keypad.")
            capture(app, "Open portrait single-column entry")
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        let landscape = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in app.frame.width > app.frame.height }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [landscape], timeout: 8), .completed)
        let save = app.buttons["Save"]
        for _ in 0..<5 {
            if save.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(save.isHittable)
        XCTAssertTrue(save.isEnabled)
        XCTAssertTrue(app.frame.contains(save.frame), "Save must fit inside the resized app viewport.")
        capture(app, "Short-height amount entry")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.staticTexts["5"].waitForExistence(timeout: 5))
        XCTAssertTrue(save.isEnabled)
        // Exercise the action after a second resize, rather than relying only on geometry.
        XCUIDevice.shared.orientation = .landscapeLeft
        let resized = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in app.frame.width > app.frame.height }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [resized], timeout: 8), .completed)
        for _ in 0..<5 {
            if save.isHittable { break }
            app.swipeUp()
        }
        save.tap()
        XCTAssertTrue(app.buttons["home-profile"].waitForExistence(timeout: 5))
    }

    @MainActor func testWideHomeKeepsActivityAndSummaryInSeparatePanes() throws {
        continueAfterFailure = false
        let app = launch()
        guard app.frame.width >= 600 else { throw XCTSkip("Run this check on a regular-width simulator.") }
        let activity = app.scrollViews["homeActivityViewport"]
        // On Duo the application frame can stay portrait while its inner display rotates.
        let portrait: UIDeviceOrientation = activity.exists ? .landscapeLeft : .portrait
        let landscape: UIDeviceOrientation = portrait == .portrait ? .landscapeLeft : .portrait
        defer { XCUIDevice.shared.orientation = portrait }
        XCUIDevice.shared.orientation = portrait
        let preview = app.descendants(matching: .any).matching(identifier: "home-activity-preview").firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        XCTAssertFalse(app.scrollViews["homeActivityViewport"].exists,
                       "Open portrait should have one continuous Home scroll, not nested half-height panes.")
        capture(app, "Open portrait continuous Home")
        XCUIDevice.shared.orientation = landscape
        let summary = app.scrollViews["home-spending-canvas"]
        XCTAssertTrue(activity.waitForExistence(timeout: 8))
        XCTAssertFalse(preview.exists)
        XCTAssertTrue(summary.exists)
        XCTAssertLessThanOrEqual(summary.frame.maxX, activity.frame.minX + 1)
        XCTAssertTrue(app.buttons["See all transactions"].isHittable)
        capture(app, "Open landscape adjacent Home panes")
        XCUIDevice.shared.orientation = portrait
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
    }

    @MainActor func testCompactNativeHomeUsesOneScrollAndThreeRecentRows() throws {
        let app = launch(systemNavigation: true)
        guard app.frame.width < 600 else { throw XCTSkip("Run the compact flow check on an iPhone simulator.") }
        XCTAssertTrue(app.scrollViews["home-adaptive-scroll"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.scrollViews["homeActivityViewport"].exists)
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "home-activity-transaction-"))
        XCTAssertEqual(rows.count, 3)
        capture(app, "Compact Home recent activity")
    }

    @MainActor func testLandscapePanesFitTheVisibleViewport() throws {
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = launch(landscape: true)
        guard app.frame.width >= 1000 else { throw XCTSkip("Run on the regular-width landscape simulator.") }
        let summary = app.scrollViews["home-spending-canvas"]
        let activity = app.scrollViews["homeActivityViewport"]
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertTrue(activity.exists)
        XCTAssertTrue(app.frame.contains(summary.frame))
        XCTAssertTrue(app.frame.contains(activity.frame))
        capture(app, "Landscape Home stable initial layout")
    }

    @MainActor func testOnboardingRemainsScrollableInShortLandscape() {
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchEnvironment["SPENDY_UI_TEST_MODE"] = "standard"
        app.launchArguments = ["--onboarding", "--onboarding-step=0"]
        app.launch()
        let next = app.buttons["Get started"]
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        XCTAssertTrue(next.isHittable)
        XCTAssertTrue(app.scrollViews.firstMatch.exists)
        capture(app, "Short-height onboarding")
        next.tap()
        XCTAssertTrue(app.buttons["Continue"].waitForExistence(timeout: 5))
    }

    @MainActor func testCreationSheetsKeepFieldsAndActionsAboveKeyboard() {
        continueAfterFailure = false
        let app = launch(systemNavigation: true)
        app.buttons["home-profile"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Accounts")).firstMatch.tap()
        app.buttons["Add Account"].firstMatch.tap()
        verifyDraftField("Account name", in: app)
        closeDiscardingDraft(in: app)
        let back = app.descendants(matching: .any).matching(identifier: "BackButton").firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5))
        back.tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Categories,")).firstMatch.tap()
        for (action, field) in [("Create a Category", "Category name"), ("Create a Folder", "Folder name")] {
            app.buttons["Add Options Menu"].tap()
            app.buttons[action].tap()
            verifyDraftField(field, in: app)
            closeDiscardingDraft(in: app)
        }
        let search = app.textFields["Search categories"]
        search.tap()
        search.typeText("Groceries")
        XCTAssertTrue(app.buttons["Groceries, expense category"].waitForExistence(timeout: 5))
        XCTAssertTrue(search.isHittable)
        XCTAssertLessThanOrEqual(search.frame.maxY, app.keyboards.firstMatch.frame.minY + 1)
        capture(app, "Category search reserves keyboard and control space")
    }

    @MainActor private func verifyDraftField(_ name: String, in app: XCUIApplication) {
        let field = app.textFields[name]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "The sheet must contain its form.")
        field.tap()
        field.typeText("Layout check")
        let create = app.buttons["Create"]
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(create.isHittable)
        XCTAssertTrue(create.isEnabled)
        XCTAssertLessThanOrEqual(create.frame.maxY, app.keyboards.firstMatch.frame.minY + 1)
        XCTAssertLessThanOrEqual(field.frame.maxY, create.frame.minY)
        capture(app, "\(name) and Create above keyboard")
    }

    @MainActor private func closeDiscardingDraft(in app: XCUIApplication) {
        let close = app.buttons.matching(identifier: "Close").allElementsBoundByIndex.first { $0.isHittable }
        XCTAssertNotNil(close)
        close?.tap()
        app.alerts["Discard Changes?"].buttons["Discard Changes"].tap()
    }

    @MainActor func testReceiptCategorySearchAndReviewKeepControlsReachable() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["SPENDY_UI_TEST_MODE"] = "analytics"
        app.launchEnvironment["SPENDY_UI_TEST_RECEIPT_INTRO"] = "seen"
        app.launchEnvironment["SPENDY_DISABLE_INSIGHT_ROTATION"] = "1"
        app.launchEnvironment["SPENDY_UI_TEST_RECEIPT_TEXT"] = "Paytm\nPaid Successfully\nRs. 750\nTo\nCorner Cafe\n12 Oct 2026\nUPI Ref No: 123456789012"
        app.launch()
        app.buttons["Add Transaction"].tap()
        app.buttons["Add receipt"].tap()
        let paste = app.descendants(matching: .any).matching(identifier: "Paste image").firstMatch
        XCTAssertTrue(paste.waitForExistence(timeout: 5))
        paste.tap()
        let note = app.buttons["receipt-review-note"]
        XCTAssertTrue(note.waitForExistence(timeout: 20))
        app.buttons["receipt-review-category"].tap()
        let search = app.textFields["Search category"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("No matching fixture")
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "category-picker-no-results")
            .firstMatch.waitForExistence(timeout: 5))
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "No matching fixture".count))
        search.typeText("Groceries")
        let groceries = app.buttons["category-picker-groceries"]
        XCTAssertTrue(groceries.waitForExistence(timeout: 5))
        XCTAssertTrue(groceries.isHittable)
        XCTAssertLessThanOrEqual(groceries.frame.maxY, search.frame.minY)
        capture(app, "Receipt category search and results above keyboard")
        groceries.tap()
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["receipt-review-category"].value as? String, "Groceries")
        let close = app.buttons.matching(identifier: "Close").allElementsBoundByIndex.first { $0.isHittable }
        XCTAssertNotNil(close, "Receipt review must retain a reachable Close control.")
        let add = app.buttons["add-scanned-receipt"]
        XCTAssertTrue(add.isHittable)
        XCTAssertTrue(app.frame.contains(add.frame))
        let title = app.staticTexts["receipt-review-title"]
        XCTAssertTrue(title.exists)
        XCTAssertLessThanOrEqual(title.frame.maxY, note.frame.minY)
        capture(app, "Receipt report between native header and action bars")
        close?.tap()
        XCTAssertTrue(app.buttons["Add receipt"].waitForExistence(timeout: 5))
    }

    @MainActor private func tab(_ title: String, in app: XCUIApplication) -> XCUIElement {
        // iPad's floating native tabs can be exposed as cells rather than a TabBar.
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", title)).firstMatch
    }

    @MainActor private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
