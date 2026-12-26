//
//  Ledger.swift
//  Mint
//
//  Created by Andy Joe on 10/2/26.
//

import Foundation

/// The fields the ledger math needs. `LedgerEntry` (the plain copy the views use), `Entry` and
/// the tests' `TestItem` conform.
protocol LedgerItem {
    var kind: EntryKind { get }
    var amountCents: Int { get }
    var date: Date? { get }
    var dueDate: Date? { get }
    var category: String { get }
    /// When it was added to Mint.
    var createdAt: Date { get }
    var isRepeating: Bool { get }
}

extension LedgerItem {
    /// Positive when money comes in, negative when it goes out.
    var signedCents: Int { kind.sign * amountCents }

    /// Sort key by when it happens; entries with no date sort last.
    var sortDate: Date { date ?? dueDate ?? .distantFuture }
}

/// Where an entry stands, worked out from its date alone.
enum EntryStatus: CaseIterable {
    /// No date yet, so nothing's scheduled.
    case unpaid
    /// Dated in the future; counts as paid automatically on that day.
    case scheduled
    /// Dated today or earlier: the money has moved.
    case paid
}

struct BalancePoint: Equatable {
    var day: Date
    var cents: Int
    var isProjected: Bool
}

struct ForecastStep<Item: LedgerItem> {
    var item: Item
    /// The day the money is expected to move.
    var day: Date
    /// The projected balance right after this entry.
    var balanceAfter: Int
}

/// What can be spent now without the balance dropping below a limit before more money comes in.
struct FreeToSpend<Item: LedgerItem> {
    /// Never negative.
    var cents: Int
    /// The lowest the balance is expected to get until then.
    var lowest: BalancePoint
    /// The money that comes in next. `nil` if none is expected, and then it's the next four weeks.
    var refill: ForecastStep<Item>?
}

struct Totals: Equatable {
    var income = 0
    var subsidies = 0
    var spending = 0
    var investments = 0

    subscript(kind: EntryKind) -> Int {
        get {
            switch kind {
            case .income: income
            case .subsidy: subsidies
            case .spend: spending
            case .investment: investments
            }
        }
        set {
            switch kind {
            case .income: income = newValue
            case .subsidy: subsidies = newValue
            case .spend: spending = newValue
            case .investment: investments = newValue
            }
        }
    }

    var moneyIn: Int { income + subsidies }
    var moneyOut: Int { spending + investments }
    var net: Int { moneyIn - moneyOut }
}

struct CategoryTotal: Equatable {
    var name: String
    var cents: Int
}

struct MonthTotals: Equatable {
    var month: Date
    var totals: Totals
}

/// A point the balance counts from: the starting balance or a manual adjustment.
struct BalanceCheckpoint: Equatable {
    var day: Date
    /// The balance at the start of `day`, before that day's entries.
    var baseCents: Int
    /// Breaks ties between checkpoints on the same day; the newer one wins.
    var createdAt: Date = .distantPast
}

/// All balance and statistics math, as plain functions of the entries.
///
/// The balance counts from the newest checkpoint. Paid entries dated before that day are history:
/// they show up in statistics but are already part of the balance that was entered.
struct Ledger: Equatable {
    /// How many days ahead Coming up looks.
    static let comingUpDays = 28
    /// Unpaid entries due within this many days are due soon.
    static let dueSoonDays = 7
    /// How many weeks back everyday spending is worked out from, and how many it takes to tell.
    static let everydayWeeks = 8
    static let everydayMinimumWeeks = 3

    /// Oldest first. Never empty.
    let checkpoints: [BalanceCheckpoint]
    let today: Date
    let calendar: Calendar
    /// What the forecast sets aside each week for everyday spending. 0 leaves it out.
    var weeklyEverydayCents = 0
    /// The start of tomorrow, and of the day after the due-soon window. Comparing dates against
    /// these is much cheaper than finding the start of each entry's day.
    private let tomorrow: Date
    private let dueSoonEnd: Date

    init(checkpoints: [BalanceCheckpoint], today: Date, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: today)
        let sorted = checkpoints
            .map { BalanceCheckpoint(day: calendar.startOfDay(for: $0.day), baseCents: $0.baseCents, createdAt: $0.createdAt) }
            .sorted { ($0.day, $0.createdAt) < ($1.day, $1.createdAt) }
        self.checkpoints = sorted.isEmpty ? [BalanceCheckpoint(day: today, baseCents: 0)] : sorted
        self.today = today
        self.calendar = calendar
        let nextDay = { (days: Int) in calendar.startOfDay(for: calendar.date(byAdding: .day, value: days, to: today) ?? today) }
        self.tomorrow = nextDay(1)
        self.dueSoonEnd = nextDay(Self.dueSoonDays + 1)
    }

    /// The checkpoint the current balance counts from.
    var currentCheckpoint: BalanceCheckpoint {
        checkpoints[checkpoints.count - 1]
    }

    /// Paid entries from this day on change the balance; earlier ones are history.
    var balanceStartDay: Date {
        currentCheckpoint.day
    }

    func day(_ date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    /// The start of the day `days` after `date`. Counts from, and snaps back to, the start of the
    /// day so it works where daylight saving time starts at midnight.
    func addingDays(_ days: Int, to date: Date) -> Date {
        day(calendar.date(byAdding: .day, value: days, to: day(date)) ?? date)
    }

    /// How many days after today `date` is. Counts days on the calendar, not hours, so it works
    /// where daylight saving time starts at midnight.
    private func daysAhead(of date: Date) -> Int {
        guard let start = calendar.ordinality(of: .day, in: .era, for: today),
              let end = calendar.ordinality(of: .day, in: .era, for: date)
        else { return 0 }
        return end - start
    }

    // MARK: - Status

    func status(of item: some LedgerItem) -> EntryStatus {
        guard let date = item.date else { return .unpaid }
        return date < tomorrow ? .paid : .scheduled
    }

    /// Unpaid, and its due date has passed.
    func isOverdue(_ item: some LedgerItem) -> Bool {
        guard status(of: item) == .unpaid, let due = item.dueDate else { return false }
        return due < today
    }

    /// Unpaid, and due between today and `dueSoonDays` from now.
    func isDueSoon(_ item: some LedgerItem) -> Bool {
        guard status(of: item) == .unpaid, let due = item.dueDate else { return false }
        return due >= today && due < dueSoonEnd
    }

    /// Scheduled for a day after it's due.
    func isScheduledLate(_ item: some LedgerItem) -> Bool {
        guard status(of: item) == .scheduled, let date = item.date, let due = item.dueDate else { return false }
        return day(date) > day(due)
    }

    /// Paid and dated on or after the day the balance counts from.
    func countsTowardBalance(_ item: some LedgerItem) -> Bool {
        guard let date = item.date, date < tomorrow else { return false }
        return date >= balanceStartDay
    }

    /// When a pending entry should move money: its scheduled date, else its due date (or today if
    /// that's passed). `nil` if it's paid or has neither date.
    func expectedDay(of item: some LedgerItem) -> Date? {
        switch status(of: item) {
        case .paid: nil
        case .scheduled: item.date.map(day)
        case .unpaid: item.dueDate.map { max(day($0), today) }
        }
    }

    // MARK: - Balance

    func currentBalance<Item: LedgerItem>(_ items: [Item]) -> Int {
        items.reduce(currentCheckpoint.baseCents) { total, item in
            countsTowardBalance(item) ? total + item.signedCents : total
        }
    }

    /// The actual balance at the end of a past day or today. `nil` for future days and days
    /// before the first checkpoint.
    func actualBalance<Item: LedgerItem>(atEndOf date: Date, _ items: [Item]) -> Int? {
        let target = day(date)
        guard target <= today, target >= checkpoints[0].day else { return nil }
        return dailyBalances(items, from: target, through: target).first { !$0.isProjected }?.cents
    }

    /// The start-of-day balance to store when someone says their balance was `amountCents` on `date`.
    /// Entries already paid that day count as part of that amount.
    func checkpointBase<Item: LedgerItem>(forBalance amountCents: Int, on date: Date, _ items: [Item]) -> Int {
        let target = day(date)
        let paidThatDay = items.reduce(0) { total, item in
            guard status(of: item) == .paid, let date = item.date, day(date) == target else { return total }
            return total + item.signedCents
        }
        return amountCents - paidThatDay
    }

    /// Pending entries in the order they're expected, each with the balance right after it, less
    /// everyday spending until then. Entries with no dates are left out, since there's no telling
    /// when they'll happen.
    func forecast<Item: LedgerItem>(_ items: [Item]) -> [ForecastStep<Item>] {
        // Each entry's fields are read once, not on every comparison.
        let pending = items.compactMap { item in
            expectedDay(of: item).map { (item: item, day: $0, isInflow: item.kind.isInflow, cents: item.amountCents, signed: item.signedCents) }
        }
        let ordered = pending.sorted { a, b in
            if a.day != b.day { return a.day < b.day }
            // Same day: money in first, then larger amounts first.
            if a.isInflow != b.isInflow { return a.isInflow }
            return a.cents > b.cents
        }
        var balance = currentBalance(items)
        return ordered.map { step in
            balance += step.signed
            return ForecastStep(item: step.item, day: step.day, balanceAfter: balance - everydayCents(through: step.day))
        }
    }

    /// End-of-day balances from `start` through `end`. Days up to today are actual; days from today
    /// on are projected, less everyday spending until then. Today appears twice: as it is, and with
    /// today's pending entries (such as overdue bills) counted. A checkpoint resets the balance on
    /// its day. Days before the first checkpoint are worked out backward from it.
    func dailyBalances<Item: LedgerItem>(_ items: [Item], from start: Date, through end: Date) -> [BalancePoint] {
        let origin = checkpoints[0].day
        let first = day(start)
        let last = day(end)
        guard first <= last else { return [] }

        // Paid entries before both the range and the first checkpoint never change a shown day.
        let oldestNeeded = min(first, origin)
        var paid: [Date: Int] = [:]
        var pending: [Date: Int] = [:]
        for item in items {
            if status(of: item) == .paid, let date = item.date {
                guard date >= oldestNeeded else { continue }
                paid[day(date), default: 0] += item.signedCents
            } else if let expected = expectedDay(of: item) {
                pending[expected, default: 0] += item.signedCents
            }
        }
        // Checkpoints are oldest first, so the newest one on a day wins.
        var baseByDay: [Date: Int] = [:]
        for checkpoint in checkpoints {
            baseByDay[checkpoint.day] = checkpoint.baseCents
        }

        var points: [BalancePoint] = []

        // Before the first checkpoint: its opening balance is the previous day's closing balance,
        // and each earlier day's closing balance subtracts what was paid the day after.
        if first < origin {
            var earlier: [BalancePoint] = []
            var balance = checkpoints[0].baseCents
            var current = addingDays(-1, to: origin)
            while current >= first {
                if current <= min(last, today) {
                    earlier.append(BalancePoint(day: current, cents: balance, isProjected: false))
                }
                balance -= paid[current] ?? 0
                current = addingDays(-1, to: current)
            }
            points += earlier.reversed()
        }

        var balance = 0
        var current = origin
        while current <= min(last, today) {
            if let base = baseByDay[current] {
                balance = base
            }
            balance += paid[current] ?? 0
            if current >= first {
                points.append(BalancePoint(day: current, cents: balance, isProjected: false))
            }
            current = addingDays(1, to: current)
        }

        let projectionStart = max(first, today)
        // When the range starts after today, entries expected before it still count.
        var projected = currentBalance(items) + pending.filter { $0.key < projectionStart }.values.reduce(0, +)
        current = projectionStart
        var ahead = daysAhead(of: projectionStart)
        while current <= last {
            projected += pending[current] ?? 0
            points.append(BalancePoint(day: current, cents: projected - everydayCents(days: ahead), isProjected: true))
            current = addingDays(1, to: current)
            ahead += 1
        }
        return points
    }

    /// The lowest projected balance among `points`, from today on, and the first day it happens.
    func lowestBalance(in points: [BalancePoint]) -> BalancePoint? {
        points.filter { $0.isProjected && $0.day >= today }.min { $0.cents < $1.cents }
    }

    /// What's free to spend above `limit`: the room left at the balance's lowest point in the next
    /// four weeks, and on until money comes in after it. `forecast` and `points` are this ledger's,
    /// with the points starting by today.
    func freeToSpend<Item: LedgerItem>(_ forecast: [ForecastStep<Item>], points: [BalancePoint], limit: Int) -> FreeToSpend<Item>? {
        let fourWeeks = addingDays(Self.comingUpDays, to: today)
        guard let end = points.last?.day, let low = lowestBalance(in: points.filter({ $0.day <= fourWeeks })) else { return nil }
        let refill = forecast.first { $0.item.kind.isInflow && $0.day > low.day && $0.day <= end }
        // Bills and everyday spending can take it lower still before that money arrives.
        let lowest = refill.flatMap { refill in lowestBalance(in: points.filter { $0.day < refill.day }) } ?? low
        // The forecast counts late money as coming in today, but it can't be spent until it's here.
        let notHereYet = forecast.prefix { $0.day == today }.filter(\.item.kind.isInflow).reduce(0) { $0 + $1.item.amountCents }
        return FreeToSpend(cents: max(lowest.cents - notHereYet - limit, 0), lowest: lowest, refill: refill)
    }

    // MARK: - Everyday spending

    /// Paid spending Mint wasn't told about ahead of time, such as groceries and gas: not a repeat
    /// or a bill with a due date, and not added before the day it was paid.
    func isEverydaySpending(_ item: some LedgerItem) -> Bool {
        guard item.kind == .spend, item.dueDate == nil, let date = item.date, date < tomorrow, !item.isRepeating else { return false }
        return item.createdAt >= day(date)
    }

    /// Everyday spending in a usual week: the average of the last eight, leaving out the highest
    /// and the lowest so one big purchase doesn't count as a habit. 0 until there are three weeks
    /// to go by. Weeks end yesterday, since today isn't over.
    func usualWeekOfEverydaySpending<Item: LedgerItem>(_ items: [Item]) -> Int {
        let starts = (1...Self.everydayWeeks).map { addingDays(-7 * $0, to: today) }
        var weeks = Array(repeating: 0, count: starts.count)
        var first = today
        for item in items where isEverydaySpending(item) {
            guard let date = item.date, date < today else { continue }
            first = min(first, date)
            if let week = starts.firstIndex(where: { date >= $0 }) {
                weeks[week] += item.amountCents
            }
        }
        // Weeks from before anything was added say nothing about a usual one.
        let known = starts.prefix { $0 >= day(first) }.count
        guard known >= Self.everydayMinimumWeeks else { return 0 }
        let usual = weeks.prefix(known).sorted().dropFirst().dropLast()
        return usual.reduce(0, +) / usual.count
    }

    /// Everyday spending the forecast expects from tomorrow through the end of `date`.
    func everydayCents(through date: Date) -> Int {
        weeklyEverydayCents == 0 ? 0 : everydayCents(days: daysAhead(of: date))
    }

    private func everydayCents(days: Int) -> Int {
        weeklyEverydayCents * max(days, 0) / 7
    }

    // MARK: - Statistics

    /// Totals of paid entries, optionally limited to a range of days.
    func totals<Item: LedgerItem>(_ items: [Item], in range: ClosedRange<Date>? = nil) -> Totals {
        let span = range.map(span(of:))
        var totals = Totals()
        for item in items where status(of: item) == .paid {
            guard let date = item.date else { continue }
            if let span, !span.contains(date) { continue }
            totals[item.kind] += item.amountCents
        }
        return totals
    }

    /// Totals of pending entries expected within a range of days.
    func pendingTotals<Item: LedgerItem>(_ items: [Item], in range: ClosedRange<Date>? = nil) -> Totals {
        var totals = Totals()
        for item in items {
            guard let expected = expectedDay(of: item) else { continue }
            if let range, !range.contains(expected) { continue }
            totals[item.kind] += item.amountCents
        }
        return totals
    }

    /// Paid spending by category, largest first. Categories differing only in capitalization are
    /// merged under the first spelling seen; blank ones go under "Uncategorized".
    func spendingByCategory<Item: LedgerItem>(_ items: [Item], in range: ClosedRange<Date>? = nil) -> [CategoryTotal] {
        let span = range.map(span(of:))
        var totals: [String: CategoryTotal] = [:]
        for item in items where item.kind == .spend && status(of: item) == .paid {
            guard let date = item.date else { continue }
            if let span, !span.contains(date) { continue }
            let trimmed = item.category.trimmingCharacters(in: .whitespaces)
            let name = trimmed.isEmpty ? "Uncategorized" : trimmed
            totals[name.lowercased(), default: CategoryTotal(name: name, cents: 0)].cents += item.amountCents
        }
        return totals.values.sorted { $0.cents != $1.cents ? $0.cents > $1.cents : $0.name < $1.name }
    }

    /// Paid totals for each of the last `count` months, oldest first, ending with this month.
    func monthlyTotals<Item: LedgerItem>(_ items: [Item], months count: Int) -> [MonthTotals] {
        guard let thisMonth = calendar.dateInterval(of: .month, for: today)?.start else { return [] }
        let months = (0..<max(count, 0)).reversed().compactMap { calendar.date(byAdding: .month, value: -$0, to: thisMonth) }
        guard let first = months.first else { return [] }
        var byMonth = Array(repeating: Totals(), count: months.count)
        for item in items where status(of: item) == .paid {
            // Months are oldest first, so the entry's month is the last one starting on or before it.
            guard let date = item.date, date >= first,
                  let index = months.lastIndex(where: { $0 <= date })
            else { continue }
            byMonth[index][item.kind] += item.amountCents
        }
        return zip(months, byMonth).map { MonthTotals(month: $0, totals: $1) }
    }

    /// A day in the month or year before the one containing `date`, and one in the month or year
    /// after it. `earlier` is `nil` when nothing was paid before then, and `later` when `date` is
    /// in the current one.
    func neighbors<Item: LedgerItem>(of date: Date, by period: StatsPeriod, _ items: [Item]) -> (earlier: Date?, later: Date?) {
        guard let range = period.range(containing: date, calendar: calendar) else { return (nil, nil) }
        let hasEarlier = items.contains { ($0.date ?? .distantFuture) < range.lowerBound }
        let hasLater = range.upperBound < today
        return (
            hasEarlier ? period.moving(date, by: -1, calendar: calendar) : nil,
            hasLater ? period.moving(date, by: 1, calendar: calendar) : nil
        )
    }

    /// The instants a range of days covers, from the start of its first day to the start of the
    /// day after its last.
    private func span(of range: ClosedRange<Date>) -> Range<Date> {
        let start = day(range.lowerBound)
        return start..<max(addingDays(1, to: range.upperBound), start)
    }
}

/// The time span the statistics screen covers.
enum StatsPeriod: String, CaseIterable, Identifiable {
    case month
    case year
    case allTime

    var id: String { rawValue }

    var title: String {
        switch self {
        case .month: "Month"
        case .year: "Year"
        case .allTime: "All Time"
        }
    }

    /// The month or year containing `date`, like "December 2026" or "2026". `nil` for all time.
    func name(containing date: Date) -> String? {
        switch self {
        case .month: DayText.month(date)
        case .year: DayText.year(date)
        case .allTime: nil
        }
    }

    /// The days in the month or year containing `date`, or `nil` for all time.
    func range(containing date: Date, calendar: Calendar) -> ClosedRange<Date>? {
        switch self {
        case .month: Self.dayRange(of: .month, containing: date, calendar: calendar)
        case .year: Self.dayRange(of: .year, containing: date, calendar: calendar)
        case .allTime: nil
        }
    }

    /// The date `count` months or years after `date` (before it, when negative), or `nil` for all time.
    func moving(_ date: Date, by count: Int, calendar: Calendar) -> Date? {
        switch self {
        case .month: calendar.date(byAdding: .month, value: count, to: date)
        case .year: calendar.date(byAdding: .year, value: count, to: date)
        case .allTime: nil
        }
    }

    /// First day through last day of the month or year containing `date`.
    private static func dayRange(of component: Calendar.Component, containing date: Date, calendar: Calendar) -> ClosedRange<Date>? {
        guard let interval = calendar.dateInterval(of: component, for: date),
              let lastDay = calendar.date(byAdding: .day, value: -1, to: interval.end)
        else { return nil }
        return interval.start...calendar.startOfDay(for: lastDay)
    }
}
