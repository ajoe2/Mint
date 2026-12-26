//
//  BackupTests.swift
//  MintTests
//
//  Created by Andy Joe on 12/26/26.
//

import Foundation
import SwiftData
import Testing
@testable import Mint

/// A class, so `deinit` can delete each test's files when it finishes.
@MainActor
final class BackupTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    let now = day(2026, 10, 15).addingTimeInterval(14 * 3_600)

    var storeURL: URL { folder.appending(path: "default.store") }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    /// A store on disk, like the app's own.
    private func openStorage(_ settings: String) -> Storage {
        Storage(storeURL: storeURL, defaults: testDefaults(settings))
    }

    private func context(of storage: Storage) throws -> ModelContext {
        try #require(storage.container?.mainContext)
    }

    /// Sample data, plus what the sample data doesn't have.
    private func insertEverything(into context: ModelContext) throws {
        SampleData.insert(into: context, today: now)
        let lease = Entry(kind: .spend, title: "Café “Léa”, 2nd floor\n🌿", amountCents: 1, date: nil, dueDate: day(2026, 11, 30), notes: "Line one\nLine two")
        context.insert(lease)
        Scheduler.startSeries(with: lease, frequency: .quarterly, endDate: day(2027, 6, 30), in: context, today: now)
        try context.save()
    }

    /// The backup with its repeats in order of name, since a store returns them in any order.
    private func inOrder(_ backup: Backup) -> Backup {
        var ordered = backup
        let order = backup.repeats.indices.sorted { backup.repeats[$0].title < backup.repeats[$1].title }
        ordered.repeats = order.map { backup.repeats[$0] }
        for index in ordered.entries.indices {
            ordered.entries[index].repeatIndex = backup.entries[index].repeatIndex.flatMap(order.firstIndex)
        }
        ordered.entries.sort { ($0.createdAt, $0.title) < ($1.createdAt, $1.title) }
        return ordered
    }

    private func names(in context: ModelContext) throws -> [String] {
        try context.fetch(FetchDescriptor<Entry>()).map(\.title).sorted()
    }

    @Test func everythingComesBack() throws {
        let original = try makeContext()
        try insertEverything(into: original)
        let settings = testDefaults("backup-from")
        settings.set(false, forKey: SettingsKey.everydaySpending)
        settings.set(500_00, forKey: SettingsKey.lowBalanceLimit)
        let backup = try Backup(of: original, defaults: settings, now: now)
        #expect(backup.repeats.count == 7 && backup.balances.count == 2)
        #expect(backup.entries.contains { $0.repeatIndex == nil } && backup.entries.contains { $0.repeatIndex != nil })

        let file = try backup.encoded()
        let read = try Backup(data: file)
        #expect(read == backup)
        #expect(String(decoding: file, as: UTF8.self).contains(#""dueDate" : "2026-11-30""#))

        // Into a Mint with other data and settings, which all go.
        let other = try makeContext()
        other.undoManager = UndoManager()
        BalanceAdjustment.setStartingBalance(1_00, on: now, in: other)
        other.insert(Entry(kind: .income, title: "Old", amountCents: 1_00, date: now))
        let otherSettings = testDefaults("backup-to")
        otherSettings.set(7, forKey: SettingsKey.reminderDaysBefore)
        try read.restore(into: other, defaults: otherSettings)

        #expect(try inOrder(Backup(of: other, defaults: otherSettings, now: now)) == inOrder(backup))
        #expect(otherSettings.object(forKey: SettingsKey.reminderDaysBefore) == nil)
        #expect(other.undoManager?.canUndo == false)

        // Repeats still work as repeats.
        let lease = try #require(try other.fetch(FetchDescriptor<RecurringSeries>()).first { $0.frequency == .quarterly })
        #expect(lease.entries?.count == 3)
        #expect(lease.endDate == day(2027, 6, 30))
    }

    @Test func badFilesAreTurnedAwayBeforeAnythingChanges() throws {
        let context = try makeContext()
        try insertEverything(into: context)
        let good = try Backup(of: context, defaults: testDefaults("backup-bad"), now: now)
        func problem(_ change: (inout Backup) -> Void) throws -> Backup.Problem? {
            var bad = good
            change(&bad)
            let data = try bad.encoded()
            return #expect(throws: Backup.Problem.self) { try Backup(data: data) }
        }
        #expect(try problem { $0.app = "Notes" } == .notABackup)
        #expect(try problem { $0.version = 99 } == .tooNew)
        #expect(try problem { $0.entries[0].kind = "loan" } == .damaged)
        #expect(try problem { $0.entries[0].repeatIndex = 40 } == .damaged)
        #expect(try problem { $0.repeats[0].frequency = "hourly" } == .damaged)
        #expect(try problem { $0.balances = [] } == .damaged)

        let text = try String(decoding: good.encoded(), as: UTF8.self)
        for (data, expected) in [
            (Data("hello".utf8), Backup.Problem.notABackup),
            (Data("{}".utf8), .notABackup),
            (Data(text.dropLast(400).utf8), .notABackup),
            (Data(text.replacingOccurrences(of: "2026-11-30", with: "2026-11-31").utf8), .damaged),
        ] {
            #expect(throws: expected) { try Backup(data: data) }
        }
    }

    /// If the new data can't be written, the old data is still there.
    @Test func aRestoreThatCantBeSavedChangesNothing() throws {
        let storage = openStorage("backup-readonly")
        try insertEverything(into: context(of: storage))
        let before = try names(in: context(of: storage))

        let schema = Schema(AppEnvironment.models)
        let readOnly = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: storeURL, allowsSave: false))
        let settings = testDefaults("backup-unsaved")
        settings.set(500_00, forKey: SettingsKey.lowBalanceLimit)
        let small = try smallBackup()
        #expect(throws: (any Error).self) { try small.restore(into: readOnly.mainContext, defaults: settings) }
        #expect(try names(in: readOnly.mainContext) == before)
        #expect(settings.integer(forKey: SettingsKey.lowBalanceLimit) == 500_00)
    }

    /// One balance and one entry.
    private func smallBackup() throws -> Backup {
        let context = try makeContext()
        BalanceAdjustment.setStartingBalance(75_00, on: now, in: context)
        context.insert(Entry(kind: .spend, title: "Lunch", amountCents: 12_00, date: now))
        try context.save()
        return try Backup(of: context, defaults: testDefaults("backup-small"), now: now)
    }

    @Test func restoringKeepsACopyOfWhatWasThere() throws {
        let storage = openStorage("backup-replace")
        try insertEverything(into: context(of: storage))
        let before = try storage.backup(now: now)

        try storage.replaceEverything(with: smallBackup(), now: now)
        #expect(try names(in: context(of: storage)) == ["Lunch"])

        let kept = try #require(storage.backups).url.appending(path: "Before restoring, 2026-10-15 at 14.00.00.json")
        let copy = try Backup(data: Data(contentsOf: kept))
        #expect(copy == before)
        try storage.replaceEverything(with: copy, now: now.addingTimeInterval(60))
        #expect(try inOrder(storage.backup(now: now)) == inOrder(before))
    }

    /// Repeats are filled in up to a year ahead of today, not of the day the backup was made.
    @Test func anOldBackupsRepeatsCatchUp() throws {
        let storage = openStorage("backup-old")
        let context = try makeContext()
        BalanceAdjustment.setStartingBalance(75_00, on: now, in: context)
        let rent = Entry(kind: .spend, title: "Rent", amountCents: 1_500_00, date: day(2026, 10, 1))
        context.insert(rent)
        Scheduler.startSeries(with: rent, frequency: .monthly, endDate: nil, in: context, today: now)
        try context.save()

        try storage.replaceEverything(with: Backup(of: context, defaults: testDefaults("backup-old-from")), now: day(2027, 6, 1))
        let dates = try self.context(of: storage).fetch(FetchDescriptor<Entry>()).compactMap(\.date)
        #expect(dates.max() == day(2028, 6, 1))
        #expect(Set(dates).count == dates.count)
    }

    @Test func keepsTheLastFourteenDays() throws {
        let storage = openStorage("backup-daily")
        let backups = try #require(storage.backups)
        storage.keepDailyCopy(now: now)
        #expect(backups.dailyCopies.isEmpty, "There's nothing to keep yet")

        BalanceAdjustment.setStartingBalance(75_00, on: now, in: try context(of: storage))
        try FileManager.default.createDirectory(at: backups.url, withIntermediateDirectories: true)
        let other = backups.url.appending(path: "Before restoring, 2026-10-01 at 09.00.00.json")
        try Data().write(to: other)
        let days = (0..<20).map { Ledger(checkpoints: [], today: now).addingDays($0, to: now) }
        for day in days {
            storage.keepDailyCopy(now: day)
        }
        #expect(backups.dailyCopies.map(\.day) == days.suffix(14).reversed().map { CalendarDay($0) })
        #expect(FileManager.default.fileExists(atPath: other.path(percentEncoded: false)))
    }

    /// The copy from when Mint was opened stays until it quits.
    @Test func todaysCopyIsBroughtUpToDateOnQuit() throws {
        let storage = openStorage("backup-quit")
        let context = try context(of: storage)
        BalanceAdjustment.setStartingBalance(75_00, on: now, in: context)
        storage.keepDailyCopy(now: now)
        context.insert(Entry(kind: .spend, title: "Lunch", amountCents: 12_00, date: now))

        func kept() throws -> [String] {
            let copy = try #require(storage.backups?.dailyCopies.first)
            return try Backup(data: Data(contentsOf: copy.url)).entries.map(\.title)
        }
        storage.keepDailyCopy(now: now)
        #expect(try kept().isEmpty)
        storage.keepDailyCopy(isQuitting: true, now: now)
        #expect(try kept() == ["Lunch"])
        #expect(storage.backups?.dailyCopies.count == 1)
    }

    @Test func dataThatCantBeOpenedIsKeptAndReplaced() throws {
        let junk = Data(repeating: 0x41, count: 50_000)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try junk.write(to: storeURL)
        let defaults = testDefaults("backup-recover")
        let storage = Storage(storeURL: storeURL, defaults: defaults)
        #expect(storage.container == nil)
        // Trying again doesn't change the file.
        storage.open()
        #expect(storage.container == nil)
        #expect(try Data(contentsOf: storeURL) == junk)

        try storage.replaceEverything(with: smallBackup(), now: now)
        #expect(try names(in: context(of: storage)) == ["Lunch"])
        let kept = try #require(storage.backups).url.appending(path: "Data Mint couldn't open, 2026-10-15 at 14.00.00/default.store")
        #expect(try Data(contentsOf: kept) == junk)

        // It opens normally from then on.
        let reopened = Storage(storeURL: storeURL, defaults: defaults)
        #expect(try names(in: context(of: reopened)) == ["Lunch"])
    }

    @Test func resettingErasesMintsOwnCopies() throws {
        let storage = openStorage("backup-reset")
        let context = try context(of: storage)
        BalanceAdjustment.setStartingBalance(75_00, on: now, in: context)
        storage.keepDailyCopy(now: now)
        #expect(storage.backups?.dailyCopies.count == 1)
        AppReset.eraseAll(in: context, defaults: testDefaults("backup-reset"), backups: storage.backups)
        #expect(storage.isEmpty)
        #expect(storage.backups?.dailyCopies.isEmpty == true)
    }

    @Test func spreadsheetsListEverythingOldestFirst() throws {
        let context = try makeContext()
        let ledger = Ledger(checkpoints: [], today: now)
        let start = BalanceAdjustment(day: day(2026, 10, 1), amountCents: 1_000_00, baseCents: 1_000_00)
        let correction = BalanceAdjustment(day: day(2026, 10, 14), amountCents: 950_00, baseCents: 950_00, previousCents: 987_50)
        let rent = Entry(kind: .spend, title: "Rent", amountCents: 1_650_00, date: day(2026, 11, 1), dueDate: day(2026, 11, 5), category: "Housing")
        let bonus = Entry(kind: .income, title: "Bonus, \"spring\"", amountCents: 5, date: day(2026, 10, 2), notes: "Two\nlines")
        let someday = Entry(kind: .investment, title: "Fund", amountCents: 12_30, date: nil)
        [rent, bonus, someday].forEach(context.insert)
        rent.series = RecurringSeries(frequency: .monthly, endDate: nil, first: rent)

        let csv = SpreadsheetExport.csv(entries: [someday, rent, bonus], balances: [correction, start], ledger: ledger)
        #expect(String(decoding: csv, as: UTF8.self) == "\u{FEFF}" + [
            "Date,Name,Kind,Category,Amount,Status,Due date,Repeats,Notes",
            "2026-10-01,Starting balance,Balance,,1000.00,,,,",
            "2026-10-02,\"Bonus, \"\"spring\"\"\",Income,,0.05,Received,,,\"Two\nlines\"",
            "2026-10-14,Manual adjustment,Balance,,-37.50,,,,Set to 950.00",
            "2026-11-01,Rent,Spend,Housing,-1650.00,Scheduled,2026-11-05,Monthly,",
            ",Fund,Investment,,-12.30,Not invested,,,",
        ].map { $0 + "\r\n" }.joined())
    }
}
