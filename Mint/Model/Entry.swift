//
//  Entry.swift
//  Mint
//
//  Created by Andy Joe on 10/2/26.
//

import Foundation
import SwiftData

/// A single spend, income, investment, or subsidy.
@Model
final class Entry {
    var kindRaw: String = EntryKind.spend.rawValue
    var title: String = ""
    /// Always positive; the kind decides the direction.
    var amountCents: Int = 0
    /// `date` and `dueDate` as stored: `CalendarDay` numbers.
    var dateNumber: Int?
    var dueDateNumber: Int?
    var category: String = ""
    var notes: String = ""
    var createdAt: Date = Date.now
    /// Set when this entry is an occurrence of a repeating series.
    var series: RecurringSeries?
    /// Position in its series (0 is the first). `nil` for one-offs and for occurrences made before
    /// this was stored.
    var occurrenceIndex: Int?
    /// See `Removable`.
    var isRemoved: Bool = false

    /// Where `date` and `dueDate` used to be stored. See `OldDates`.
    @Attribute(originalName: "date") var oldDate: Date?
    @Attribute(originalName: "dueDate") var oldDueDate: Date?

    init(
        kind: EntryKind,
        title: String,
        amountCents: Int,
        date: Date?,
        dueDate: Date? = nil,
        category: String = "",
        notes: String = ""
    ) {
        self.kindRaw = kind.rawValue
        self.title = title
        self.amountCents = amountCents
        self.date = date
        self.dueDate = dueDate
        self.category = category
        self.notes = notes
        self.createdAt = .now
    }

    /// When the money moves: today or earlier is paid, later is scheduled, `nil` is unpaid.
    var date: Date? {
        get { dateNumber.map { CalendarDay(number: $0).start } }
        set { dateNumber = newValue.map { CalendarDay($0).number } }
    }

    /// Deadline, if any.
    var dueDate: Date? {
        get { dueDateNumber.map { CalendarDay(number: $0).start } }
        set { dueDateNumber = newValue.map { CalendarDay($0).number } }
    }

    var kind: EntryKind {
        get { EntryKind(rawValue: kindRaw) ?? .spend }
        set { kindRaw = newValue.rawValue }
    }

    var isRepeating: Bool { series != nil }
}

extension Entry: LedgerItem {}
