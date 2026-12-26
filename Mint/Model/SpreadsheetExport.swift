//
//  SpreadsheetExport.swift
//  Mint
//
//  Created by Andy Joe on 12/26/26.
//

import Foundation

/// Every entry and balance as a CSV file, for Numbers, Excel and the like. For reading, not
/// restoring; that's what `Backup` is for.
enum SpreadsheetExport {
    private static let columns = ["Date", "Name", "Kind", "Category", "Amount", "Status", "Due date", "Repeats", "Notes"]

    /// Oldest first, with anything undated at the end.
    static func csv(entries: [Entry], balances: [BalanceAdjustment], ledger: Ledger) -> Data {
        func text(_ date: Date?) -> String {
            date.map { CalendarDay($0, calendar: ledger.calendar).text } ?? ""
        }
        let entryRows = entries.map { entry in
            (date: entry.sortDate, createdAt: entry.createdAt, fields: [
                text(entry.date), entry.title, entry.kind.title, entry.category, amount(entry.signedCents),
                ledger.status(of: entry).label(for: entry.kind), text(entry.dueDate), entry.series?.frequency.title ?? "", entry.notes,
            ])
        }
        // A manual adjustment is a change, like an entry; the starting balance is an amount.
        let balanceRows = balances.map { balance in
            (date: balance.day, createdAt: balance.createdAt, fields: [
                text(balance.day), balance.title, "Balance", "", amount(balance.changeCents ?? balance.amountCents),
                "", "", "", balance.isStartingBalance ? "" : "Set to \(amount(balance.amountCents))",
            ])
        }
        let rows = (entryRows + balanceRows)
            .sorted { ($0.date, $0.createdAt) < ($1.date, $1.createdAt) }
            .map(\.fields)
        let lines = ([columns] + rows).map { $0.map { quoted($0) }.joined(separator: ",") }
        // The mark at the start tells Excel the file is UTF-8.
        return Data(("\u{FEFF}" + lines.joined(separator: "\r\n") + "\r\n").utf8)
    }

    /// "-1650.00", which every spreadsheet reads as a number.
    private static func amount(_ cents: Int) -> String {
        String(format: "%@%d.%02d", cents < 0 ? "-" : "", abs(cents) / 100, abs(cents) % 100)
    }

    /// Puts quotes around a field that would otherwise be split.
    private static func quoted(_ field: String) -> String {
        guard field.contains(where: { ",\"".contains($0) || $0.isNewline }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
