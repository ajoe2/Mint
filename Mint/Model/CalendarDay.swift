//
//  CalendarDay.swift
//  Mint
//
//  Created by Andy Joe on 12/26/26.
//

import Foundation

/// A day on the calendar, like January 1, 2027. A `Date` is a moment, which falls on different
/// days in different time zones; this is the same day everywhere, so it's how days are stored.
struct CalendarDay: Hashable, Comparable {
    /// The day as digits, like 20270101, so days compare in order.
    private(set) var number: Int

    init(number: Int) {
        self.number = number
    }

    /// The day `date` falls on in the calendar's time zone.
    init(_ date: Date, calendar: Calendar = .current) {
        let parts = Self.gregorian(in: calendar.timeZone).dateComponents([.year, .month, .day], from: date)
        number = (parts.year ?? 0) * 10_000 + (parts.month ?? 0) * 100 + (parts.day ?? 0)
    }

    /// Reads text like "2027-01-01". `nil` if there's no such day.
    init?(text: String) {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.map(\.count) == [4, 2, 2], text.utf8.allSatisfy({ $0 == UInt8(ascii: "-") || (48...57).contains($0) }),
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
        else { return nil }
        let components = DateComponents(year: year, month: month, day: day)
        guard components.isValidDate(in: Self.gregorian(in: .gmt)) else { return nil }
        number = year * 10_000 + month * 100 + day
    }

    /// "2027-01-01"
    var text: String {
        String(format: "%04d-%02d-%02d", number / 10_000, number / 100 % 100, number % 100)
    }

    /// The start of the day in the calendar's time zone.
    func date(in calendar: Calendar = .current) -> Date {
        let gregorian = Self.gregorian(in: calendar.timeZone)
        // From noon, since some places skip midnight when daylight saving time starts.
        let noon = DateComponents(year: number / 10_000, month: number / 100 % 100, day: number % 100, hour: 12)
        return gregorian.date(from: noon).map(gregorian.startOfDay(for:)) ?? .distantPast
    }

    /// The start of the day where the Mac is now. Setting it changes to the day the new date falls
    /// on, for date pickers.
    var start: Date {
        get {
            // Remembered, since entries share days and this is asked for every one of them whenever
            // the data changes.
            let calendar = Calendar.current
            if calendar.timeZone != Self.startsTimeZone {
                Self.startsTimeZone = calendar.timeZone
                Self.starts = [:]
            }
            if let start = Self.starts[number] { return start }
            let start = date(in: calendar)
            Self.starts[number] = start
            return start
        }
        set { self = CalendarDay(newValue) }
    }

    private static var startsTimeZone: TimeZone?
    private static var starts: [Int: Date] = [:]

    static func < (first: CalendarDay, second: CalendarDay) -> Bool {
        first.number < second.number
    }

    /// Always Gregorian, whatever calendar the Mac shows dates in.
    private static func gregorian(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}

/// Written as text, so a backup can be read by people, too.
extension CalendarDay: Codable {
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let day = CalendarDay(text: text) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "\(text) isn't a day")
        }
        self = day
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(text)
    }
}
