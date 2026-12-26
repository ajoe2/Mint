//
//  AppModel.swift
//  Mint
//
//  Created by Andy Joe on 10/2/26.
//

import Foundation
import Observation
import SwiftData

/// Window-level state that the menu commands and the views share.
@Observable
final class AppModel {
    var selection: Screen = .overview
    var editor: EditorRoute?
    /// Where the Adjust Balance sheet is open, if anywhere.
    var adjustingBalance: BalanceSheetPlace?
    /// The toolbar search text. Results show in Transactions.
    var searchText = ""
    var transactionFilter = TransactionFilter.all
    /// A day in the month or year Statistics shows. `nil` for the current one.
    var statsDay: Date?
    /// True while the welcome screen asks for a starting balance, or the recovery screen shows.
    var isSettingUp = false
    /// True while a file panel or a question about a backup is open.
    var isChoosingFile = false
    /// Bumped to focus the toolbar search field (Edit ▸ Find…).
    var searchFocusRequest = 0
    /// Bumped to focus the visible list and select its first row, e.g. after Return in search.
    var listFocusRequest = 0

    /// True when the tabs show with no sheet over them, so menu commands can act.
    var isBrowsing: Bool {
        !isSettingUp && !hasSheet
    }

    var hasSheet: Bool {
        editor != nil || adjustingBalance != nil || isChoosingFile
    }

    /// The kind a new entry starts as: the one Transactions is filtered to, or a spend.
    var newEntryKind: EntryKind {
        selection == .transactions ? transactionFilter.entryKind ?? .spend : .spend
    }

    /// What New Entry opens: a repeat while Repeats shows, or else an entry of `newEntryKind`.
    var newEntry: EditorRoute {
        selection == .repeats ? .newRepeat : .new(newEntryKind)
    }

    /// Returns to Overview with nothing open, after everything is erased or replaced.
    func reset() {
        selection = .overview
        editor = nil
        adjustingBalance = nil
        searchText = ""
        transactionFilter = .all
        statsDay = nil
    }
}

/// The window the Adjust Balance sheet shows in: the main window (Overview and ⇧⌘B) or Settings.
enum BalanceSheetPlace {
    case main
    case settings
}

extension AppModel {
    /// Shows or hides the Adjust Balance sheet in `place`, for a sheet's `isPresented`.
    func isAdjustingBalance(in place: BalanceSheetPlace) -> Bool {
        adjustingBalance == place
    }

    func setAdjustingBalance(_ isShown: Bool, in place: BalanceSheetPlace) {
        if isShown {
            adjustingBalance = place
        } else if adjustingBalance == place {
            adjustingBalance = nil
        }
    }
}

/// The tabs, in order.
enum Screen: String, CaseIterable, Identifiable {
    case overview
    case transactions
    case statistics
    case repeats

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .transactions: "Transactions"
        case .statistics: "Statistics"
        case .repeats: "Repeats"
        }
    }

    /// The tab `offset` places away, wrapping around at either end.
    func moved(by offset: Int) -> Screen {
        let all = Self.allCases
        let index = all.firstIndex(of: self) ?? 0
        return all[(index + offset + all.count) % all.count]
    }
}

/// What Transactions shows: everything (balance adjustments included), or one kind.
enum TransactionFilter: Hashable {
    case all
    case kind(EntryKind)

    static let allCases: [TransactionFilter] = [.all] + EntryKind.allCases.map(Self.kind)

    var title: String {
        switch self {
        case .all: "All"
        case .kind(let kind): kind.pluralTitle
        }
    }

    var entryKind: EntryKind? {
        if case .kind(let kind) = self { kind } else { nil }
    }
}

/// What the entry editor sheet is showing.
enum EditorRoute: Hashable, Identifiable {
    case new(EntryKind)
    /// A new spend that starts unpaid.
    case newBill
    /// A new spend that repeats monthly.
    case newRepeat
    case edit(Entry)
    /// The repeat an entry is part of, from that entry on.
    case editRepeat(Entry)
    case duplicate(Entry)

    var id: Self { self }

    /// The entry being edited or copied.
    var entry: Entry? {
        switch self {
        case .new, .newBill, .newRepeat: nil
        case .edit(let entry), .editRepeat(let entry), .duplicate(let entry): entry
        }
    }

    /// False once the entry is deleted, e.g. by Undo while the editor is open.
    var isAvailable: Bool {
        guard let entry else { return true }
        return entry.modelContext != nil && !entry.isDeleted
    }
}

/// Keys for the settings kept in UserDefaults.
enum SettingsKey {
    static let statsPeriod = "statsPeriod"
    static let everydaySpending = "everydaySpending"
    static let dueDateReminders = "dueDateReminders"
    static let lowBalanceReminders = "lowBalanceReminders"
    static let lowBalanceLimit = "lowBalanceLimit"
    static let reminderDaysBefore = "reminderDaysBefore"
    static let reminderTime = "reminderTime"
    /// Not a setting: when the reminder for each low balance ahead was set to arrive.
    static let lowBalanceWarnings = "lowBalanceWarnings"

    /// Not a setting, and not erased: which `Storage.format` the data was last opened in.
    static let dataFormat = "dataFormat"

    /// Everything kept, for erasing it all.
    static let all = [
        statsPeriod, everydaySpending, dueDateReminders, lowBalanceReminders, lowBalanceLimit, reminderDaysBefore,
        reminderTime, lowBalanceWarnings,
    ]
}
