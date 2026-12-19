//
//  SpendyStatusPillCenter.swift
//  Spendy
//
//  Centralized transient feedback pill state for X-style top Liquid Glass notifications.
//

import SwiftUI
import UIKit

struct SpendyStatusPillIcon: Equatable {
    let symbol: String
    var monogramName: String = ""
}

struct SpendyStatusPill: Identifiable, Equatable {
    let id = UUID()
    let icons: [SpendyStatusPillIcon]
    let title: String
    var amountText: String? = nil
    var duration: TimeInterval = 2.8

    init(
        icons: [SpendyStatusPillIcon],
        title: String,
        amountText: String? = nil,
        duration: TimeInterval = 2.8
    ) {
        self.icons = icons
        self.title = title
        self.amountText = amountText
        self.duration = duration
    }

    init(
        symbol: String,
        monogramName: String = "",
        title: String,
        amountText: String? = nil,
        duration: TimeInterval = 2.8
    ) {
        self.init(
            icons: [SpendyStatusPillIcon(symbol: symbol, monogramName: monogramName)],
            title: title,
            amountText: amountText,
            duration: duration
        )
    }

    var accessibilitySummary: String {
        if let amountText, !amountText.isEmpty {
            return "\(title), \(amountText)"
        }
        return title
    }
}

@MainActor
@Observable
final class SpendyStatusPillCenter {
    static let shared = SpendyStatusPillCenter()

    private(set) var current: SpendyStatusPill?
    private var dismissTask: Task<Void, Never>?
    private var isPaused = false

    private init() {}

    func show(_ pill: SpendyStatusPill) {
        dismissTask?.cancel()
        isPaused = false

        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
            current = pill
        }

        UIAccessibility.post(notification: .announcement, argument: pill.accessibilitySummary)
        scheduleDismiss(after: pill.duration)
    }

    func show(
        symbol: String,
        monogramName: String = "",
        title: String,
        amountText: String? = nil,
        duration: TimeInterval = 2.8
    ) {
        show(
            SpendyStatusPill(
                symbol: symbol,
                monogramName: monogramName,
                title: title,
                amountText: amountText,
                duration: duration
            )
        )
    }

    func dismiss() {
        dismissTask?.cancel()
        dismissTask = nil
        isPaused = false

        withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
            current = nil
        }
    }

    func pauseAutoDismiss() {
        guard !isPaused else { return }
        isPaused = true
        dismissTask?.cancel()
        dismissTask = nil
    }

    func resumeAutoDismiss() {
        guard isPaused, let current else { return }
        isPaused = false
        scheduleDismiss(after: max(1.2, current.duration * 0.5))
    }

    private func scheduleDismiss(after delay: TimeInterval) {
        dismissTask?.cancel()
        dismissTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(delay))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }
}
