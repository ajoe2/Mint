//
//  EverydaySpendingTests.swift
//  MintTests
//
//  Created by Andy Joe on 12/26/26.
//

import Foundation
import Testing
@testable import Mint

/// Today is Oct 15, 2026. The starting balance is $1,000 as of Aug 1.
@MainActor
struct EverydaySpendingTests {
    let ledger = Ledger(startingBalanceCents: 1_000_00, startDate: day(2026, 8, 1), today: day(2026, 10, 15))

    private func purchase(_ cents: Int, daysAgo: Int) -> TestItem {
        TestItem(kind: .spend, amountCents: cents, date: ledger.addingDays(-daysAgo, to: ledger.today))
    }

    /// $100 in the middle of each of the last `count` weeks.
    private func steadyWeeks(_ count: Int) -> [TestItem] {
        (0..<count).map { purchase(100_00, daysAgo: 7 * $0 + 4) }
    }

    @Test func countsOnlySpendingThatWasntPlanned() {
        let groceries = purchase(80_00, daysAgo: 3)
        #expect(ledger.isEverydaySpending(groceries))

        var addedThatDay = groceries
        addedThatDay.createdAt = day(2026, 10, 12).addingTimeInterval(3_600)
        #expect(ledger.isEverydaySpending(addedThatDay))

        var rent = groceries, phoneBill = groceries, flight = groceries, paycheck = groceries, fund = groceries, scheduled = groceries, unpaid = groceries
        rent.isRepeating = true
        phoneBill.dueDate = day(2026, 10, 14)
        flight.createdAt = day(2026, 10, 1)
        paycheck.kind = .income
        fund.kind = .investment
        scheduled.date = day(2026, 10, 16)
        unpaid.date = nil
        for planned in [rent, phoneBill, flight, paycheck, fund, scheduled, unpaid] {
            #expect(!ledger.isEverydaySpending(planned))
        }
    }

    @Test func oneBigPurchaseIsntAHabit() {
        let laptop = purchase(2_000_00, daysAgo: 10)
        #expect(ledger.usualWeekOfEverydaySpending(steadyWeeks(8)) == 100_00)
        #expect(ledger.usualWeekOfEverydaySpending(steadyWeeks(8) + [laptop]) == 100_00)
        // Nor is a week without any.
        #expect(ledger.usualWeekOfEverydaySpending(Array(steadyWeeks(8).dropFirst()) + [laptop]) == 100_00)
    }

    @Test func looksBackEightWeeks() {
        let older = (8..<20).map { purchase(900_00, daysAgo: 7 * $0 + 4) }
        #expect(ledger.usualWeekOfEverydaySpending(steadyWeeks(8) + older) == 100_00)
    }

    @Test func needsThreeWeeksToGoBy() {
        #expect(ledger.usualWeekOfEverydaySpending([TestItem]()) == 0)
        #expect(ledger.usualWeekOfEverydaySpending(steadyWeeks(2)) == 0)
        // The third week back starts 21 days ago, and today isn't over, so it isn't part of any week.
        #expect(ledger.usualWeekOfEverydaySpending(steadyWeeks(2) + [purchase(100_00, daysAgo: 20)]) == 0)
        #expect(ledger.usualWeekOfEverydaySpending(steadyWeeks(2) + [purchase(100_00, daysAgo: 21)]) == 100_00)
        #expect(ledger.usualWeekOfEverydaySpending(steadyWeeks(2) + [purchase(100_00, daysAgo: 21), purchase(500_00, daysAgo: 0)]) == 100_00)
    }

    @Test func theForecastTakesItOffDayByDay() {
        var ledger = ledger
        ledger.weeklyEverydayCents = 70_00
        let bill = TestItem(kind: .spend, amountCents: 200_00, date: day(2026, 10, 29))

        let points = ledger.dailyBalances([bill], from: day(2026, 10, 14), through: day(2026, 11, 12))
        func projected(_ date: Date) -> Int? { points.first { $0.isProjected && $0.day == date }?.cents }
        #expect(points.filter { !$0.isProjected }.map(\.cents) == [1_000_00, 1_000_00])
        #expect(projected(day(2026, 10, 15)) == 1_000_00)
        #expect(projected(day(2026, 10, 16)) == 990_00)
        #expect(projected(day(2026, 10, 22)) == 930_00)
        #expect(projected(day(2026, 11, 12)) == 1_000_00 - 200_00 - 280_00)

        // The same day has the same balance however it's asked for.
        #expect(ledger.dailyBalances([bill], from: day(2026, 10, 29), through: day(2026, 10, 29)).last?.cents == 660_00)
        #expect(ledger.forecast([bill]).map(\.balanceAfter) == [660_00])

        #expect(ledger.currentBalance([bill]) == 1_000_00)
        #expect(ledger.everydayCents(through: day(2026, 11, 12)) == 280_00)
        #expect(ledger.everydayCents(through: day(2026, 10, 1)) == 0)
    }

    /// Half-dollar amounts and odd weeks still add up to whole weeks exactly.
    @Test func wholeWeeksAreExact() {
        var ledger = ledger
        ledger.weeklyEverydayCents = 95_83
        #expect(ledger.everydayCents(through: day(2026, 10, 22)) == 95_83)
        #expect(ledger.everydayCents(through: day(2026, 11, 12)) == 4 * 95_83)
    }

    /// In Havana, daylight saving time starts at midnight, so Mar 8, 2026 begins at 1:00.
    @Test func countsDaysWhereMidnightIsSkipped() throws {
        var havana = Calendar(identifier: .gregorian)
        havana.timeZone = try #require(TimeZone(identifier: "America/Havana"))
        func havanaDay(_ day: Int) -> Date {
            havana.startOfDay(for: havana.date(from: DateComponents(year: 2026, month: 3, day: day, hour: 12))!)
        }
        var ledger = Ledger(checkpoints: [], today: havanaDay(8), calendar: havana)
        ledger.weeklyEverydayCents = 7_00
        #expect(ledger.everydayCents(through: havanaDay(9)) == 1_00)
        #expect(ledger.everydayCents(through: havanaDay(15)) == 7_00)
    }
}
