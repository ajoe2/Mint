//
//  DayTextTests.swift
//  MintTests
//
//  Created by Andy Joe on 10/2/26.
//

import Foundation
import Testing
@testable import Mint

@MainActor
struct DayTextTests {
    @Test func relativeDatesNameNearbyDays() {
        let today = day(2026, 10, 15)
        #expect(DayText.relative(today, today: today) == "Today")
        #expect(DayText.relative(day(2026, 10, 16), today: today) == "Tomorrow")
        #expect(DayText.relative(day(2026, 10, 14), today: today) == "Yesterday")
        #expect(DayText.relative(day(2026, 10, 20), today: today) != DayText.short(day(2026, 10, 20), today: today))
    }

    /// In December, "Jan 7" can only be the one coming up.
    @Test func comingDatesNeedNoYear() {
        let today = day(2026, 12, 26)
        let year = day(2027, 1, 7).formatted(.dateTime.year())
        #expect(!DayText.short(day(2027, 1, 7), today: today).contains(year))
        #expect(DayText.relative(day(2027, 1, 7), today: today) == day(2027, 1, 7).formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
        #expect(DayText.short(day(2027, 11, 7), today: today).contains(year))
        #expect(DayText.relative(day(2025, 12, 24), today: today).contains(day(2025, 12, 24).formatted(.dateTime.year())))
    }
}
