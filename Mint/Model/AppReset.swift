//
//  AppReset.swift
//  Mint
//
//  Created by Andy Joe on 10/2/26.
//

import Foundation
import SwiftData

/// Erases all entries, repeating series, balance adjustments and settings, and Mint's own copies
/// of them. Can't be undone.
enum AppReset {
    static func eraseAll(in context: ModelContext, defaults: UserDefaults, backups: BackupFolder?) {
        let undoManager = context.undoManager
        undoManager?.disableUndoRegistration()
        defer {
            undoManager?.enableUndoRegistration()
            // Earlier Undo steps would refer to erased data.
            undoManager?.removeAllActions()
        }

        try? deleteAll(in: context)
        context.saveNow()
        SettingsKey.all.forEach(defaults.removeObject(forKey:))
        backups?.removeAll()
    }

    /// Deletes everything in `context`, without saving.
    static func deleteAll(in context: ModelContext) throws {
        func delete<Model: PersistentModel>(_ type: Model.Type) throws {
            try context.fetch(FetchDescriptor<Model>()).forEach(context.delete)
        }
        try delete(Entry.self)
        try delete(RecurringSeries.self)
        try delete(BalanceAdjustment.self)
    }
}
