//
//  OldDates.swift
//  Mint
//
//  Created by Andy Joe on 12/26/26.
//

import Foundation
import SwiftData

/// Mint used to store a day as the moment it began wherever the Mac was, so days moved when the
/// Mac did. This turns those moments into days, once, and empties the properties that held them.
enum OldDates {
    /// Converts everything in one save. Throws without changing anything if that fails.
    static func convert(in context: ModelContext) throws {
        do {
            for entry in try context.fetch(FetchDescriptor<Entry>(predicate: #Predicate { $0.oldDate != nil || $0.oldDueDate != nil })) {
                entry.dateNumber = entry.oldDate.map { day(of: $0).number } ?? entry.dateNumber
                entry.dueDateNumber = entry.oldDueDate.map { day(of: $0).number } ?? entry.dueDateNumber
                entry.oldDate = nil
                entry.oldDueDate = nil
            }
            for balance in try context.fetch(FetchDescriptor<BalanceAdjustment>(predicate: #Predicate { $0.oldDay != nil })) {
                balance.dayNumber = balance.oldDay.map { day(of: $0).number } ?? balance.dayNumber
                balance.oldDay = nil
            }
            for series in try context.fetch(FetchDescriptor<RecurringSeries>()) where series.oldAnchorDate != nil || series.oldAnchorDueDate != nil || series.oldEndDate != nil {
                series.anchorDateNumber = series.oldAnchorDate.map { day(of: $0).number } ?? series.anchorDateNumber
                series.anchorDueDateNumber = series.oldAnchorDueDate.map { day(of: $0).number } ?? series.anchorDueDateNumber
                series.endDateNumber = series.oldEndDate.map { day(of: $0).number } ?? series.endDateNumber
                series.oldAnchorDate = nil
                series.oldAnchorDueDate = nil
                series.oldEndDate = nil
            }
            if context.hasChanges { try context.save() }
        } catch {
            context.rollback()
            throw error
        }
    }

    /// The day that began at `moment` where it was saved, which could be another time zone.
    static func day(of moment: Date, calendar: Calendar = .current) -> CalendarDay {
        // Midnights are on a quarter hour everywhere. Anything else wasn't one, so go by the day here.
        let isMidnightElsewhere = calendar.startOfDay(for: moment) != moment
            && moment.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 15 * 60) == 0
        guard isMidnightElsewhere else { return CalendarDay(moment, calendar: calendar) }
        // From New Zealand to Hawaii, a day begins between 11:00 GMT the day before and 10:00 GMT
        // that day. 13 hours later it's that day in GMT, whichever it was.
        var gmt = Calendar(identifier: .gregorian)
        gmt.timeZone = .gmt
        return CalendarDay(moment.addingTimeInterval(13 * 60 * 60), calendar: gmt)
    }
}
