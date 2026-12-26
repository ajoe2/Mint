//
//  EntryDraft.swift
//  Mint
//
//  Created by Andy Joe on 10/2/26.
//

import Foundation

/// The editor's working copy of an entry, applied on Save.
struct EntryDraft: Equatable {
    var kind: EntryKind { didSet { updateStartingStatus() } }
    var title = ""
    var amountText = ""
    var category = ""
    var hasDate = false
    var date: Date {
        get { day.start }
        set {
            let newDay = CalendarDay(newValue)
            if newDay != day { hasStartingStatus = false }
            day = newDay
        }
    }
    var hasDueDate = false { didSet { updateStartingStatus() } }
    var dueDate: Date {
        get { dueDay.start }
        set { dueDay = CalendarDay(newValue) }
    }
    var notes = ""
    /// `nil` means the entry doesn't repeat.
    var frequency: Frequency?
    var hasEndDate = false
    var endDate: Date {
        get { endDay.start }
        set { endDay = CalendarDay(newValue) }
    }

    // Kept as days, so they don't move if the Mac changes time zone while the editor is open.
    private var day: CalendarDay
    private var dueDay: CalendarDay
    private var endDay: CalendarDay
    /// The category filled in from the name.
    private var filledCategory = ""
    /// True for a new entry until you pick a status or date. Until then, its status follows its
    /// kind and due date.
    private var hasStartingStatus = false

    init(kind: EntryKind, today: Date, calendar: Calendar = .current) {
        self.kind = kind
        day = CalendarDay(today, calendar: calendar)
        dueDay = day
        endDay = CalendarDay(calendar.date(byAdding: .year, value: 1, to: today) ?? today, calendar: calendar)
        hasStartingStatus = true
        updateStartingStatus()
    }

    init(entry: Entry, today: Date, calendar: Calendar = .current) {
        self.init(kind: entry.kind, today: today, calendar: calendar)
        // An entry you already have keeps its own status.
        hasStartingStatus = false
        title = entry.title
        amountText = Money.editingText(fromCents: entry.amountCents)
        category = entry.category
        notes = entry.notes
        hasDate = entry.date != nil
        if let date = entry.date {
            self.date = date
        }
        if let due = entry.dueDate {
            hasDueDate = true
            dueDate = due
        }
        if let series = entry.series {
            frequency = series.frequency
            if let end = series.endDate {
                hasEndDate = true
                endDate = end
            }
        }
    }

    /// The repeat `entry` is part of, from `entry` on: its dates, with everything else from the
    /// repeat itself, since an entry can be changed by itself.
    init(repeatFrom entry: Entry, today: Date, calendar: Calendar = .current) {
        self.init(entry: entry, today: today, calendar: calendar)
        guard let series = entry.series else { return }
        kind = EntryKind(rawValue: series.kindRaw) ?? kind
        title = series.title
        amountText = Money.editingText(fromCents: series.amountCents)
        category = series.category
        notes = series.notes
    }

    /// A new spend that repeats monthly.
    static func monthly(today: Date, calendar: Calendar = .current) -> EntryDraft {
        var draft = EntryDraft(kind: .spend, today: today, calendar: calendar)
        draft.frequency = .monthly
        return draft
    }

    /// A new spend that's still to be paid.
    static func bill(today: Date, calendar: Calendar = .current) -> EntryDraft {
        var draft = EntryDraft(kind: .spend, today: today, calendar: calendar)
        draft.setStatus(.unpaid, today: today, calendar: calendar)
        return draft
    }

    var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var amountCents: Int? {
        Money.parseCents(amountText)
    }

    /// Repeating needs at least one date to repeat from.
    var canRepeat: Bool {
        hasDate || hasDueDate
    }

    /// The date a repeat counts from: the payment date, else the due date.
    var repeatStart: Date? {
        hasDate ? date : hasDueDate ? dueDate : nil
    }

    var isValid: Bool {
        !trimmedTitle.isEmpty && (amountCents ?? 0) > 0
    }

    var repeatEndDate: Date? {
        frequency != nil && hasEndDate ? endDate : nil
    }

    func hasSameRepeatRule(as other: EntryDraft) -> Bool {
        frequency == other.frequency && repeatEndDate == other.repeatEndDate
    }

    func status(today: Date, calendar: Calendar = .current) -> EntryStatus {
        guard hasDate else { return .unpaid }
        return calendar.startOfDay(for: date) <= calendar.startOfDay(for: today) ? .paid : .scheduled
    }

    /// Switches the status, moving the date only if it no longer fits (paid can't be in the
    /// future; scheduled can't be today or earlier).
    mutating func setStatus(_ status: EntryStatus, today: Date, calendar: Calendar = .current) {
        hasStartingStatus = false
        let today = calendar.startOfDay(for: today)
        switch status {
        case .paid:
            hasDate = true
            if calendar.startOfDay(for: date) > today { date = today }
        case .scheduled:
            hasDate = true
            if calendar.startOfDay(for: date) <= today {
                date = calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: today) ?? today)
            }
        case .unpaid:
            hasDate = false
        }
    }

    /// Purchases are mostly added after the fact, so new spending starts as paid today. Other kinds
    /// start unpaid, and so does anything with a due date, like a bill.
    private mutating func updateStartingStatus() {
        guard hasStartingStatus else { return }
        if kind == .spend && !hasDueDate {
            hasDate = true
        } else if hasDueDate || frequency == nil {
            // With neither date, a repeat would have nothing to count from.
            hasDate = false
        }
    }

    /// Puts the entry under `category`, the one its name usually has, or takes that back if the name
    /// has changed. Leaves a category you picked alone.
    mutating func fillCategory(_ category: String?) {
        guard self.category == filledCategory else { return }
        filledCategory = category ?? ""
        self.category = filledCategory
    }

    func apply(to entry: Entry) {
        entry.kind = kind
        entry.title = trimmedTitle
        entry.amountCents = amountCents ?? entry.amountCents
        entry.category = category.trimmingCharacters(in: .whitespacesAndNewlines)
        entry.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        applyDates(to: entry)
    }

    func applyDates(to entry: Entry) {
        entry.date = hasDate ? date : nil
        entry.dueDate = hasDueDate ? dueDate : nil
    }

    /// Whether saving would change either of `entry`'s dates.
    func changesDates(of entry: Entry) -> Bool {
        (hasDate ? date : nil) != entry.date || (hasDueDate ? dueDate : nil) != entry.dueDate
    }

    func makeEntry() -> Entry {
        let entry = Entry(kind: kind, title: "", amountCents: 0, date: nil)
        apply(to: entry)
        return entry
    }
}
