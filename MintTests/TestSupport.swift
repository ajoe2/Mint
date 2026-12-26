//
//  TestSupport.swift
//  MintTests
//
//  Created by Andy Joe on 10/2/26.
//

import Foundation
import SwiftData
@testable import Mint

/// A plain stand-in for `Entry` when testing the ledger math.
struct TestItem: LedgerItem {
    var kind: EntryKind
    var amountCents: Int
    var date: Date?
    var dueDate: Date? = nil
    var category: String = ""
    /// Added after it was paid, unless a test says otherwise.
    var createdAt: Date = .distantFuture
    var isRepeating = false
}

/// Midnight at the start of the given day in the current calendar.
func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
    Calendar.current.date(from: DateComponents(year: year, month: month, day: day))!
}

/// Runs `body` as if the Mac were in another time zone. Tests on the main actor don't overlap
/// unless they wait for something, so no other test sees the change.
@MainActor
func inTimeZone(_ identifier: String, _ body: () throws -> Void) rethrows {
    let usual = NSTimeZone.default
    defer { NSTimeZone.default = usual }
    NSTimeZone.default = TimeZone(identifier: identifier)!
    try body()
}

/// A fresh, empty in-memory store with every model.
@MainActor
func makeContext() throws -> ModelContext {
    let container = try ModelContainer(
        for: Schema(AppEnvironment.models),
        configurations: ModelConfiguration(UUID().uuidString, isStoredInMemoryOnly: true)
    )
    return ModelContext(container)
}

/// Saves the entries in a fresh store so each gets its permanent ID.
@MainActor
func saved(_ entries: [Entry]) throws -> [Entry] {
    let context = try makeContext()
    entries.forEach(context.insert)
    try context.save()
    return entries
}

/// An empty settings suite for one test. Each test passes its own name, and the name stays the
/// same between runs, so they reuse one file instead of leaving a new one behind every time.
func testDefaults(_ name: String) -> UserDefaults {
    let suite = "com.ajoe.Mint.tests.\(name)"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    return defaults
}

extension Backup {
    /// The same backup with everything in a set order, for comparing. A store returns its repeats
    /// in any order.
    var inOrder: Backup {
        var ordered = self
        let order = repeats.indices.sorted { (repeats[$0].title, repeats[$0].anchorIndex) < (repeats[$1].title, repeats[$1].anchorIndex) }
        ordered.repeats = order.map { repeats[$0] }
        for index in entries.indices {
            ordered.entries[index].repeatIndex = entries[index].repeatIndex.flatMap { order.firstIndex(of: $0) }
        }
        ordered.entries.sort { ($0.createdAt, $0.title) < ($1.createdAt, $1.title) }
        return ordered
    }
}

extension Ledger {
    /// A ledger with just a starting balance.
    init(startingBalanceCents: Int, startDate: Date, today: Date) {
        self.init(checkpoints: [BalanceCheckpoint(day: startDate, baseCents: startingBalanceCents)], today: today)
    }
}
