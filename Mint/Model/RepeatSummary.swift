//
//  RepeatSummary.swift
//  Mint
//
//  Created by Andy Joe on 12/26/26.
//

import Foundation
import SwiftData

/// A repeating entry as Repeats lists it: once, with when it's next and what it comes to in a month.
struct RepeatSummary: Identifiable {
    /// The next one to come. Changes to the repeat start from it.
    let next: LedgerEntry
    // From the repeat itself, not the next one, which can be changed by itself.
    let kind: EntryKind
    let title: String
    let category: String
    let amountCents: Int
    let frequency: Frequency
    let endDate: Date?

    var id: PersistentIdentifier { next.id }
    var signedCents: Int { kind.sign * amountCents }
    var monthlyCents: Int { frequency.monthlyCents(amountCents) }

    init(next: LedgerEntry, series: RecurringSeries) {
        self.next = next
        kind = EntryKind(rawValue: series.kindRaw) ?? .spend
        title = series.title
        category = series.category
        amountCents = series.amountCents
        frequency = series.frequency
        endDate = series.endDate
    }

    /// Everything that will repeat after today, the most a month first.
    static func all(in entries: [LedgerEntry], ledger: Ledger) -> [RepeatSummary] {
        let tomorrow = ledger.addingDays(1, to: ledger.today)
        var next: [PersistentIdentifier: LedgerEntry] = [:]
        for entry in entries where entry.sortDate >= tomorrow {
            guard let series = entry.seriesID, entry.date != nil || entry.dueDate != nil else { continue }
            if let earlier = next[series], earlier.sortDate <= entry.sortDate { continue }
            next[series] = entry
        }
        return next.values
            .compactMap { entry in entry.entry.series.map { RepeatSummary(next: entry, series: $0) } }
            .sorted { first, second in
                if first.monthlyCents != second.monthlyCents { return first.monthlyCents > second.monthlyCents }
                return (first.title, first.next.sortDate) < (second.title, second.next.sortDate)
            }
    }

    /// What `repeats` come to in a month, by kind.
    static func monthlyTotals(_ repeats: [RepeatSummary]) -> Totals {
        repeats.reduce(into: Totals()) { $0[$1.kind] += $1.monthlyCents }
    }
}
