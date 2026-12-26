//
//  CalendarDayTests.swift
//  MintTests
//
//  Created by Andy Joe on 12/26/26.
//

import Foundation
import SwiftData
import Testing
@testable import Mint

@MainActor
struct CalendarDayTests {
    /// The usual places, and the hard ones: the far ends of the time zones, and Havana, where
    /// daylight saving time starts at midnight.
    static let zones = ["America/Los_Angeles", "America/New_York", "Europe/London", "Asia/Tokyo", "Asia/Kolkata", "America/Havana", "Pacific/Pago_Pago", "Pacific/Kiritimati"]

    private func calendar(_ zone: String, _ identifier: Calendar.Identifier = .gregorian) throws -> Calendar {
        var calendar = Calendar(identifier: identifier)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        return calendar
    }

    @Test(arguments: zones) func isTheSameDayEverywhere(zone: String) throws {
        let calendar = try calendar(zone)
        for number in [2027_01_01, 2026_12_31, 2028_02_29, 2026_03_08, 2026_11_01] {
            let start = CalendarDay(number: number).date(in: calendar)
            #expect(calendar.startOfDay(for: start) == start)
            #expect(CalendarDay(start, calendar: calendar).number == number)
            #expect(CalendarDay(start.addingTimeInterval(20 * 3_600), calendar: calendar).number == number)
        }
    }

    /// Someone who sees dates in the Buddhist calendar still has the same data.
    @Test func ignoresTheCalendarDatesAreShownIn() throws {
        let buddhist = try calendar("Asia/Bangkok", .buddhist)
        let start = CalendarDay(number: 2027_01_01).date(in: buddhist)
        #expect(start == CalendarDay(number: 2027_01_01).date(in: try calendar("Asia/Bangkok")))
        #expect(CalendarDay(start, calendar: buddhist).number == 2027_01_01)
    }

    /// New Year's rent in New York is still New Year's rent in Los Angeles, and so is every later one.
    @Test func nothingMovesWhenTheMacDoes() throws {
        let context = try makeContext()
        let rent = Entry(kind: .spend, title: "Rent", amountCents: 1_500_00, date: nil)
        try inTimeZone("America/New_York") {
            rent.date = day(2027, 1, 1)
            rent.dueDate = day(2027, 1, 5)
            context.insert(rent)
            Scheduler.startSeries(with: rent, frequency: .monthly, endDate: day(2027, 12, 1), in: context, today: day(2026, 12, 26))
            BalanceAdjustment.setStartingBalance(1_000_00, on: day(2026, 12, 26), in: context)
            try context.save()
        }
        let balance = try #require(try context.fetch(FetchDescriptor(predicate: BalanceAdjustment.notRemoved)).first)
        for zone in ["America/Los_Angeles", "Pacific/Honolulu", "Asia/Tokyo", "Pacific/Auckland"] {
            try inTimeZone(zone) {
                #expect(rent.date == day(2027, 1, 1) && rent.dueDate == day(2027, 1, 5), "\(zone)")
                #expect(balance.day == day(2026, 12, 26), "\(zone)")

                let ledger = Ledger(checkpoints: [balance.checkpoint], today: day(2026, 12, 31))
                #expect(ledger.status(of: rent) == .scheduled, "\(zone)")
                #expect(Ledger(checkpoints: [balance.checkpoint], today: day(2027, 1, 1)).status(of: rent) == .paid, "\(zone)")

                // Repeats added here fall on the same days as the ones added there.
                Scheduler.extendAll(in: context, today: day(2027, 1, 20))
                let dates = try context.fetch(FetchDescriptor(predicate: Entry.notRemoved)).compactMap(\.dateNumber).sorted()
                #expect(dates == (1...12).map { 2027_00_01 + $0 * 100 }, "\(zone)")
            }
        }
    }

    @Test func aPickedDayStaysPicked() {
        var picked = CalendarDay(number: 2027_01_01)
        inTimeZone("America/New_York") { picked.start = day(2026, 12, 25).addingTimeInterval(15 * 3_600) }
        #expect(picked.number == 2026_12_25)
        inTimeZone("America/Los_Angeles") { #expect(picked.start == day(2026, 12, 25)) }
        inTimeZone("Asia/Tokyo") { #expect(picked.start == day(2026, 12, 25)) }
    }

    @Test func readsAndWritesText() {
        #expect(CalendarDay(text: "2027-01-01")?.number == 2027_01_01)
        #expect(CalendarDay(number: 2027_01_01).text == "2027-01-01")
        #expect(CalendarDay(text: "2028-02-29") != nil)
        for text in ["2027-02-29", "2027-13-01", "2027-1-1", "2027-01-01T00:00", "01/01/2027", "2027-01-", "", "-027-01-01", "+027-01-01"] {
            #expect(CalendarDay(text: text) == nil, "\(text)")
        }
    }

    @Test func daysCompareInOrder() {
        #expect(CalendarDay(number: 2026_12_31) < CalendarDay(number: 2027_01_01))
        #expect(CalendarDay(day(2026, 10, 15)) == CalendarDay(number: 2026_10_15))
    }
}
