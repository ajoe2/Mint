//
//  CalendarDayTests.swift
//  MintTests
//
//  Created by Andy Joe on 12/26/26.
//

import Foundation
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
