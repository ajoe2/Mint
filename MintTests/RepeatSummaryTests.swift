//
//  RepeatSummaryTests.swift
//  MintTests
//
//  Created by Andy Joe on 12/26/26.
//

import Foundation
import SwiftData
import Testing
@testable import Mint

/// Today is Oct 15, 2026 unless a test says otherwise.
@MainActor
struct RepeatSummaryTests {
    let context: ModelContext

    init() throws {
        context = try makeContext()
    }

    private func start(_ entry: Entry, _ frequency: Frequency, until end: Date? = nil, today: Date = day(2026, 10, 15)) {
        context.insert(entry)
        Scheduler.startSeries(with: entry, frequency: frequency, endDate: end, in: context, today: today)
    }

    private func repeats(today: Date = day(2026, 10, 15)) throws -> [RepeatSummary] {
        let entries = try context.fetch(FetchDescriptor(predicate: Entry.notRemoved)).map { LedgerEntry($0) }
        return RepeatSummary.all(in: entries, ledger: Ledger(checkpoints: [], today: today))
    }

    @Test func listsEachRepeatOnceWithTheMostFirst() throws {
        start(Entry(kind: .spend, title: "Rent", amountCents: 1_500_00, date: day(2026, 10, 1)), .monthly)
        start(Entry(kind: .spend, title: "Car insurance", amountCents: 640_00, date: nil, dueDate: day(2026, 12, 7)), .yearly)
        start(Entry(kind: .income, title: "Paycheck", amountCents: 1_840_00, date: day(2026, 10, 9)), .biweekly)
        context.insert(Entry(kind: .spend, title: "Flight", amountCents: 389_00, date: day(2026, 11, 20)))

        let all = try repeats()
        #expect(all.map(\.title) == ["Paycheck", "Rent", "Car insurance"])
        #expect(all.map(\.next.sortDate) == [day(2026, 10, 23), day(2026, 11, 1), day(2026, 12, 7)])
        #expect(all.map(\.monthlyCents) == [3_986_67, 1_500_00, 53_33])

        let totals = RepeatSummary.monthlyTotals(all)
        #expect(totals.spending == 1_553_33 && totals.income == 3_986_67 && totals.investments == 0)
    }

    @Test func averagesEveryFrequencyOverAYear() {
        #expect(Frequency.allCases.map { $0.monthlyCents(120_00) } == [520_00, 260_00, 120_00, 40_00, 10_00])
        #expect(Frequency.yearly.monthlyCents(100_00) == 8_33)
        #expect(Frequency.quarterly.monthlyCents(50) == 17)
    }

    /// One rent paid at a different amount doesn't change what rent costs a month.
    @Test func goesByTheRepeatNotTheNextEntry() throws {
        start(Entry(kind: .spend, title: "Rent", amountCents: 1_500_00, date: day(2026, 10, 1), category: "Housing"), .monthly)
        let next = try #require(try repeats().first?.next.entry)
        next.amountCents = 1_650_00
        next.date = day(2026, 11, 3)

        let rent = try #require(try repeats().first)
        #expect(rent.amountCents == 1_500_00)
        #expect(rent.next.date == day(2026, 11, 3))

        // Changing it starts from the repeat's amount and the next one's dates.
        let draft = EntryDraft(repeatFrom: next, today: day(2026, 10, 15))
        #expect(draft.amountCents == 1_500_00)
        #expect(draft.title == "Rent" && draft.category == "Housing" && draft.frequency == .monthly)
        #expect(draft.date == day(2026, 11, 3))
    }

    @Test func leavesOutWhatWontRepeatAgain() throws {
        start(Entry(kind: .spend, title: "Lease", amountCents: 300_00, date: day(2026, 8, 1)), .monthly, until: day(2026, 10, 10))
        start(Entry(kind: .spend, title: "Gym", amountCents: 40_00, date: day(2026, 10, 1)), .monthly)
        #expect(try repeats().map(\.title) == ["Gym"])

        let next = try #require(try repeats().first?.next.entry)
        Scheduler.deleteThisAndFuture(next, in: context, today: day(2026, 10, 15))
        #expect(try repeats().isEmpty)
        // What was already paid stays.
        #expect(try context.fetch(FetchDescriptor(predicate: Entry.notRemoved)).contains { $0.title == "Gym" })
    }

    /// Mar 1, 2027 to Mar 1, 2028 is 366 days, one more than most years.
    @Test func aYearlyRepeatIsStillListedAcrossALeapDay() throws {
        let today = day(2027, 3, 1)
        start(Entry(kind: .spend, title: "Domain", amountCents: 12_00, date: today), .yearly, today: today)
        #expect(try repeats(today: today).first?.next.date == day(2028, 3, 1))
    }
}
