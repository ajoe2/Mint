//
//  UndoTests.swift
//  MintTests
//
//  Created by Andy Joe on 12/26/26.
//

import Foundation
import SwiftData
import Testing
@testable import Mint

/// Everything is saved right away, and Undo has to work anyway.
@MainActor
struct UndoTests {
    enum Action: String, CaseIterable {
        case addEntry, addRepeat, markPaid, deleteEntry
        case deleteOneRepeat, deleteFutureRepeats, deleteWholeRepeat
        case changeFutureRepeats, changeHowOften, stopRepeating, startRepeating
        case adjustBalance, adjustBalanceBeforeTheStart, deleteStartingBalance
    }

    let today = day(2026, 10, 15)
    let context: ModelContext
    let undoManager = UndoManager()

    /// A few entries, two repeats, and two balances.
    init() throws {
        context = try makeContext()
        for (title, cents, date) in [("Lunch", 12_00, day(2026, 10, 14)), ("Gas", 48_10, day(2026, 10, 3))] {
            context.insert(Entry(kind: .spend, title: title, amountCents: cents, date: date))
        }
        context.insert(Entry(kind: .spend, title: "Phone bill", amountCents: 65_00, date: nil, dueDate: day(2026, 10, 18)))
        for (title, start) in [("Rent", day(2026, 9, 1)), ("Gym", day(2026, 10, 20))] {
            let first = Entry(kind: .spend, title: title, amountCents: 1_500_00, date: start)
            context.insert(first)
            Scheduler.startSeries(with: first, frequency: .monthly, endDate: nil, in: context, today: today)
        }
        context.insert(BalanceAdjustment(day: day(2026, 9, 1), amountCents: 5_000_00, baseCents: 5_000_00))
        context.insert(BalanceAdjustment(day: day(2026, 10, 10), amountCents: 3_000_00, baseCents: 3_000_00, previousCents: 2_900_00))
        try context.save()
        context.undoManager = undoManager
    }

    private var ledger: Ledger { Ledger(checkpoints: [], today: today) }

    private func entries(_ title: String) throws -> [Entry] {
        try context.fetch(FetchDescriptor(predicate: Entry.notRemoved)).filter { $0.title == title }.sorted { $0.sortDate < $1.sortDate }
    }

    /// Everything that isn't removed, in a form that can be compared.
    private func everything() throws -> Backup {
        try Backup(of: context, defaults: testDefaults("undo"), now: today).inOrder
    }

    /// Ends the undo step first if it's still open. In Mint, it ends with the click or key press.
    private func undo() {
        undoManager.undo()
        context.saveNow()
    }

    private func redo() {
        undoManager.redo()
        context.saveNow()
    }

    private func perform(_ action: Action) throws {
        func future(_ title: String) throws -> Entry {
            try #require(try entries(title).first { ($0.date ?? .distantPast) > today })
        }
        func change(_ entry: Entry, _ edit: (inout EntryDraft) -> Void) {
            var draft = EntryDraft(entry: entry, today: today)
            edit(&draft)
            Scheduler.updateThisAndFuture(entry, with: draft, in: context, today: today)
        }
        func adjust(on date: Date) throws {
            BalanceAdjustment.record(
                1_234_00, on: date, replacing: try context.fetch(FetchDescriptor(predicate: BalanceAdjustment.notRemoved)),
                entries: try context.fetch(FetchDescriptor(predicate: Entry.notRemoved)), ledger: ledger, in: context
            )
        }
        switch action {
        case .addEntry: context.add(Entry(kind: .income, title: "Bonus", amountCents: 500_00, date: today))
        case .addRepeat:
            let first = Entry(kind: .spend, title: "Music", amountCents: 11_99, date: today)
            context.add(first)
            Scheduler.startSeries(with: first, frequency: .weekly, endDate: nil, in: context, today: today)
        case .markPaid: try #require(try entries("Phone bill").first).date = today
        case .deleteEntry: context.remove(try #require(try entries("Lunch").first))
        case .deleteOneRepeat: context.remove(try future("Rent"))
        case .deleteFutureRepeats: Scheduler.deleteThisAndFuture(try future("Rent"), in: context, today: today)
        case .deleteWholeRepeat: Scheduler.deleteThisAndFuture(try future("Gym"), in: context, today: today)
        case .changeFutureRepeats: change(try future("Rent")) { $0.amountText = "1700" }
        case .changeHowOften: change(try future("Rent")) { $0.frequency = .biweekly }
        case .stopRepeating: change(try future("Rent")) { $0.frequency = nil }
        case .startRepeating:
            Scheduler.startSeries(with: try #require(try entries("Gas").first), frequency: .monthly, endDate: day(2027, 3, 1), in: context, today: today)
        case .adjustBalance: try adjust(on: today)
        case .adjustBalanceBeforeTheStart: try adjust(on: day(2026, 8, 20))
        case .deleteStartingBalance:
            let all = try context.fetch(FetchDescriptor(predicate: BalanceAdjustment.notRemoved))
            BalanceAdjustment.delete(try #require(all.first { $0.isStartingBalance }), from: all, in: context)
        }
        context.saveNow()
    }

    @Test(arguments: Action.allCases) func undoesAndRedoes(action: Action) throws {
        let before = try everything()
        try perform(action)
        let after = try everything()
        #expect(after != before)

        undo()
        #expect(try everything() == before, "undone")
        redo()
        #expect(try everything() == after, "redone")
        undo()
        #expect(try everything() == before, "undone again")

        // Neither topping up the repeats nor opening Mint again brings anything back.
        Scheduler.extendAll(in: context, today: today)
        #expect(try everything() == before, "topped up")
        context.undoManager = nil
        context.deleteRemoved()
        #expect(try everything() == before, "opened again")
        #expect(try context.fetchCount(FetchDescriptor<Entry>()) == before.entries.count)
        #expect(try context.fetchCount(FetchDescriptor<RecurringSeries>()) == before.repeats.count)
        #expect(try context.fetchCount(FetchDescriptor<BalanceAdjustment>()) == before.balances.count)
    }

    /// Later steps are about entries that earlier ones added, changed or deleted.
    @Test func undoesAWholeRunOfActions() throws {
        var states = [try everything()]
        for action in [Action.changeFutureRepeats, .deleteOneRepeat, .addRepeat, .markPaid, .changeHowOften, .deleteFutureRepeats, .adjustBalance, .deleteEntry, .deleteStartingBalance] {
            try perform(action)
            let after = try everything()
            undo()
            #expect(try everything() == states.last, "\(action) undone")
            redo()
            #expect(try everything() == after, "\(action) redone")
            states.append(after)
        }
        for state in states.dropLast().reversed() {
            undo()
            #expect(try everything() == state)
        }
        #expect(!undoManager.canUndo)
        for state in states.dropFirst() {
            redo()
            #expect(try everything() == state)
        }
        #expect(!undoManager.canRedo)
    }

    /// What's removed is gone from the file once Mint has been closed and opened.
    @Test func whatsRemovedIsDeletedNextTime() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "default.store")
        let defaults = testDefaults("undo-reopened")
        let first = Storage(storeURL: url, defaults: defaults)
        let context = try #require(first.container?.mainContext)
        for title in ["Lunch", "Secret"] { context.insert(Entry(kind: .spend, title: title, amountCents: 1_00, date: today)) }
        try context.save()
        context.remove(try #require(try context.fetch(FetchDescriptor<Entry>()).first { $0.title == "Secret" }))
        context.saveNow()
        #expect(try context.fetchCount(FetchDescriptor<Entry>()) == 2)

        // Out of everything that leaves Mint, too.
        #expect(try first.backup().entries.map(\.title) == ["Lunch"])
        #expect(try !String(decoding: first.spreadsheet(), as: UTF8.self).contains("Secret"))

        let second = Storage(storeURL: url, defaults: defaults)
        #expect(try second.container?.mainContext.fetch(FetchDescriptor<Entry>()).map(\.title) == ["Lunch"])
    }

    @Test func aRemovedEntryIsGoneUntilItsBack() throws {
        let lunch = try #require(try entries("Lunch").first)
        #expect(!lunch.isGone && EditorRoute.edit(lunch).isAvailable)
        context.remove(lunch)
        context.saveNow()
        #expect(lunch.isGone && !EditorRoute.edit(lunch).isAvailable)
        undo()
        #expect(!lunch.isGone && EditorRoute.edit(lunch).isAvailable)
        #expect(EditorRoute.newRepeat.isAvailable)
    }
}
