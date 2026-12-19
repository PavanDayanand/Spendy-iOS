//
//  AccountAnalyticsSheet.swift
//  Spendy
//
//  Apple HIG Bank Account Analytics Sheet.
//  Unified shared analytics architecture with live-scrubbing chart and 3 full-width sections.
//

import AppIntents
import SwiftUI

struct AccountAnalyticsSheet: View {
    let account: Account
    var spendingScope: SpendingScope? = nil
    var isSettingsPage: Bool = false
    var periodControlMorphID: String = "periodNavCapsule"
    var calendarControlMorphID: String = "calendarMenu"

    @ViewBuilder
    var body: some View {
        if #available(iOS 27.0, *) {
            content.appEntityIdentifier(
                EntityIdentifier(for: AccountAppEntity.self, identifier: account.id)
            )
        } else {
            content
        }
    }

    private var content: some View {
        SharedEntityAnalyticsSheet(
            entity: .account(account),
            isSettingsPage: isSettingsPage,
            initialType: .expense,
            spendingScope: spendingScope,
            periodControlMorphID: periodControlMorphID,
            calendarControlMorphID: calendarControlMorphID)
    }
}
