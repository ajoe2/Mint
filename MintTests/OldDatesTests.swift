//
//  OldDatesTests.swift
//  MintTests
//
//  Created by Andy Joe on 12/26/26.
//

import Foundation
import SwiftData
import Testing
@testable import Mint

/// Opening data from before days were stored as days. A class, so `deinit` can delete each test's
/// files when it finishes.
@MainActor
final class OldDatesTests {
    /// From New Zealand to Hawaii, with some that aren't whole hours from GMT, and Havana, where
    /// daylight saving time starts at midnight.
    static let zones = [
        "Pacific/Auckland", "Australia/Adelaide", "Asia/Tokyo", "Asia/Kathmandu", "Europe/London",
        "America/St_Johns", "America/Havana", "America/New_York", "America/Los_Angeles", "Pacific/Honolulu",
    ]

    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)

    var storeURL: URL { folder.appending(path: "default.store") }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    /// Puts a database made by the last version that stored moments where Mint will open it. Its
    /// entries were saved in eight time zones, and each is named after its day. It was copied while
    /// open, so everything is still in the file SQLite keeps beside the main one.
    private func placeOldData() throws -> [String: Data] {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var files: [String: Data] = [:]
        for suffix in ["", "-wal"] {
            let fixture = try #require(Bundle(for: OldDatesTests.self).url(forResource: "BeforeCalendarDays", withExtension: "store" + suffix))
            let data = try Data(contentsOf: fixture)
            try data.write(to: folder.appending(path: "default.store" + suffix))
            files["default.store" + suffix] = data
        }
        return files
    }

    /// The folders of copies made before converting.
    private func copies(of storage: Storage) throws -> [URL] {
        let folder = try #require(storage.backups).url
        guard FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("Before updating, ") }
    }

    /// Checks every date in the converted sample against the day it was meant for.
    private func expectTheRightDays(in storage: Storage) throws {
        let context = try #require(storage.container?.mainContext)
        let entries = try context.fetch(FetchDescriptor<Entry>())
        #expect(entries.count == 56)
        for entry in entries where ["Paid", "Due"].contains(entry.category) {
            let day = try #require(CalendarDay(text: entry.title)).number
            #expect(entry.dateNumber == (entry.category == "Paid" ? day : nil), "\(entry.title) from \(entry.notes)")
            #expect(entry.dueDateNumber == (entry.category == "Due" ? day : nil), "\(entry.title) from \(entry.notes)")
        }
        let someday = try #require(entries.first { $0.title == "Someday" })
        #expect(someday.date == nil && someday.dueDate == nil)

        let rents = entries.filter { $0.title == "Rent" }.sorted { ($0.occurrenceIndex ?? 0) < ($1.occurrenceIndex ?? 0) }
        #expect(rents.map(\.dateNumber) == [2026_10_31, 2026_11_30, 2026_12_31, 2027_01_31, 2027_02_28, 2027_03_31, 2027_04_30])
        #expect(rents.map(\.dueDateNumber) == [2026_11_05, 2026_12_05, 2027_01_05, 2027_02_05, 2027_03_05, 2027_04_05, 2027_05_05])
        let series = try #require(rents.first?.series)
        #expect(series.anchorDateNumber == 2026_10_31 && series.anchorDueDateNumber == 2026_11_05 && series.endDateNumber == 2027_04_30)

        let balances = try context.fetch(FetchDescriptor<BalanceAdjustment>(sortBy: [SortDescriptor(\.dayNumber)]))
        #expect(balances.map(\.dayNumber) == [2026_06_30, 2026_10_10])
        #expect(balances.map(\.amountCents) == [1_000_00, 950_00])

        #expect(entries.allSatisfy { $0.oldDate == nil && $0.oldDueDate == nil })
        #expect(balances.allSatisfy { $0.oldDay == nil })
        #expect(series.oldAnchorDate == nil && series.oldAnchorDueDate == nil && series.oldEndDate == nil)
    }

    @Test func oldDataIsCopiedThenConverted() throws {
        let files = try placeOldData()
        let defaults = testDefaults("old-dates")
        let storage = Storage(storeURL: storeURL, defaults: defaults)
        try expectTheRightDays(in: storage)

        let copy = try #require(try copies(of: storage).first)
        for (name, data) in files {
            #expect(try Data(contentsOf: copy.appending(path: name)) == data, "\(name)")
        }

        // Next time there's nothing left to convert or copy.
        let reopened = Storage(storeURL: storeURL, defaults: defaults)
        try expectTheRightDays(in: reopened)
        #expect(try copies(of: reopened).count == 1)
    }

    /// The copy opens too, in case it's ever needed.
    @Test func theCopyCanBeOpened() throws {
        _ = try placeOldData()
        let storage = Storage(storeURL: storeURL, defaults: testDefaults("old-dates-copy"))
        let copy = try #require(try copies(of: storage).first)
        try expectTheRightDays(in: Storage(storeURL: copy.appending(path: "default.store"), defaults: testDefaults("old-dates-copy-opened")))
    }

    /// If there's no room for the copy, say, the data stays as it was until there is.
    @Test func nothingIsConvertedWithoutACopy() throws {
        let files = try placeOldData()
        let inTheWay = folder.appending(path: "Backups")
        try Data().write(to: inTheWay)
        let storage = Storage(storeURL: storeURL, defaults: testDefaults("old-dates-blocked"))
        #expect(storage.container == nil)
        for (name, data) in files {
            #expect(try Data(contentsOf: folder.appending(path: name)) == data, "\(name)")
        }

        try FileManager.default.removeItem(at: inTheWay)
        storage.open()
        try expectTheRightDays(in: storage)
        #expect(try copies(of: storage).count == 1)
    }

    /// A copy that fails partway is removed, and one that's there is never touched.
    @Test func onlyWholeCopiesAreKept() throws {
        let files = try placeOldData().keys.sorted().map { folder.appending(path: $0) }
        let backups = BackupFolder(url: folder.appending(path: "Backups", directoryHint: .isDirectory))
        let copies = { try FileManager.default.contentsOfDirectory(atPath: backups.url.path(percentEncoded: false)) }
        let now = day(2026, 12, 26)
        let missing = folder.appending(path: "default.store-missing")
        #expect(throws: (any Error).self) { try backups.saveBeforeUpdating(files + [missing], now: now) }
        #expect(try copies().isEmpty)

        try backups.saveBeforeUpdating(files, now: now)
        #expect(throws: (any Error).self) { try backups.saveBeforeUpdating(files, now: now) }
        let kept = backups.url.appending(path: try #require(try copies().first))
        #expect(try FileManager.default.contentsOfDirectory(atPath: kept.path(percentEncoded: false)).count == files.count)
    }

    @Test func newDataNeedsNoCopy() throws {
        let storage = Storage(storeURL: storeURL, defaults: testDefaults("old-dates-new"))
        #expect(storage.container != nil)
        #expect(try copies(of: storage).isEmpty)
    }

    /// Every day of a year, saved in each place and opened in each other one.
    @Test(arguments: zones) func aMomentBecomesTheDayItBegan(savedIn zone: String) throws {
        func calendar(_ identifier: String) throws -> Calendar {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = try #require(TimeZone(identifier: identifier))
            return calendar
        }
        let there = try calendar(zone)
        let first = CalendarDay(number: 2026_07_01).date(in: there)
        let days = (0..<366).compactMap { there.date(byAdding: .day, value: $0, to: first) }.map { CalendarDay($0, calendar: there) }
        #expect(Set(days).count == 366)
        for place in Self.zones {
            let here = try calendar(place)
            let wrong = days.filter { OldDates.day(of: $0.date(in: there), calendar: here) != $0 }
            #expect(wrong.isEmpty, "\(wrong.count) days, opened in \(place)")
        }

        // A time that can't have been midnight anywhere is the day it is here.
        let afternoon = CalendarDay(number: 2026_12_26).date(in: there).addingTimeInterval(14 * 3_600 + 123)
        #expect(OldDates.day(of: afternoon, calendar: there) == CalendarDay(number: 2026_12_26))
    }

    /// Where Mint has always kept its data. Anywhere else, it would look empty.
    @Test func theDataIsWhereItHasAlwaysBeen() {
        let url = ModelConfiguration(schema: Schema(AppEnvironment.models)).url
        #expect(url.path(percentEncoded: false) == URL.applicationSupportDirectory.appending(path: "default.store").path(percentEncoded: false))
    }
}
