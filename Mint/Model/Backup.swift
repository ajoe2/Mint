//
//  Backup.swift
//  Mint
//
//  Created by Andy Joe on 12/26/26.
//

import Foundation
import SwiftData

/// Everything in Mint, in a form that can be saved to a file and put back: entries, repeats,
/// balances and settings.
struct Backup: Codable, Equatable {
    private static let appName = "Mint"
    /// Goes up when the format changes in a way an older Mint couldn't read.
    private static let currentVersion = 1

    struct SavedEntry: Codable, Equatable {
        var kind: String
        var title: String
        var amountCents: Int
        var date: CalendarDay?
        var dueDate: CalendarDay?
        var category: String
        var notes: String
        var createdAt: Date
        /// Which of `repeats` it's part of, if any, and its place in it.
        var repeatIndex: Int?
        var occurrenceIndex: Int?
    }

    struct SavedRepeat: Codable, Equatable {
        var frequency: String
        var anchorDate: CalendarDay?
        var anchorDueDate: CalendarDay?
        var anchorIndex: Int
        var endDate: CalendarDay?
        var nextIndex: Int
        var kind: String
        var title: String
        var amountCents: Int
        var category: String
        var notes: String
    }

    struct SavedBalance: Codable, Equatable {
        var day: CalendarDay
        var amountCents: Int
        var baseCents: Int
        var previousCents: Int?
        var createdAt: Date
    }

    /// `nil` for a setting that was never changed.
    struct SavedSettings: Codable, Equatable {
        var statsPeriod: String?
        var everydaySpending: Bool?
        var dueDateReminders: Bool?
        var lowBalanceReminders: Bool?
        var lowBalanceLimit: Int?
        var reminderDaysBefore: Int?
        var reminderTime: Int?
    }

    var app = Self.appName
    var version = Self.currentVersion
    var savedAt: Date
    var entries: [SavedEntry]
    var repeats: [SavedRepeat]
    var balances: [SavedBalance]
    var settings: SavedSettings

    /// Why a file can't be restored from.
    enum Problem: LocalizedError {
        case notABackup
        case damaged
        case tooNew

        var errorDescription: String? {
            switch self {
            case .notABackup: "This file isn't a Mint backup."
            case .damaged: "This backup is damaged."
            case .tooNew: "This backup is from a newer version of Mint."
            }
        }

        var recoverySuggestion: String? {
            switch self {
            case .notABackup, .damaged: "Nothing in Mint has changed. Choose another file."
            case .tooNew: "Nothing in Mint has changed. Update Mint, then try again."
            }
        }
    }
}

// MARK: - Making and reading one

extension Backup {
    /// Copies everything in `context`, and the settings in `defaults`.
    init(of context: ModelContext, defaults: UserDefaults, now: Date = .now) throws {
        savedAt = now

        let series = try context.fetch(FetchDescriptor(predicate: RecurringSeries.notRemoved))
        repeats = series.map { series in
            SavedRepeat(
                frequency: series.frequencyRaw,
                anchorDate: series.anchorDateNumber.map { CalendarDay(number: $0) },
                anchorDueDate: series.anchorDueDateNumber.map { CalendarDay(number: $0) },
                anchorIndex: series.anchorIndex,
                endDate: series.endDateNumber.map { CalendarDay(number: $0) },
                nextIndex: series.nextIndex,
                kind: series.kindRaw,
                title: series.title,
                amountCents: series.amountCents,
                category: series.category,
                notes: series.notes
            )
        }

        let places = Dictionary(uniqueKeysWithValues: series.enumerated().map { ($1.persistentModelID, $0) })
        entries = try context.fetch(FetchDescriptor(predicate: Entry.notRemoved, sortBy: [SortDescriptor(\.createdAt)])).map { entry in
            SavedEntry(
                kind: entry.kindRaw,
                title: entry.title,
                amountCents: entry.amountCents,
                date: entry.dateNumber.map { CalendarDay(number: $0) },
                dueDate: entry.dueDateNumber.map { CalendarDay(number: $0) },
                category: entry.category,
                notes: entry.notes,
                createdAt: entry.createdAt,
                repeatIndex: entry.series.flatMap { places[$0.persistentModelID] },
                occurrenceIndex: entry.occurrenceIndex
            )
        }

        balances = try context.fetch(FetchDescriptor(predicate: BalanceAdjustment.notRemoved, sortBy: [SortDescriptor(\.createdAt)])).map { balance in
            SavedBalance(
                day: CalendarDay(number: balance.dayNumber),
                amountCents: balance.amountCents,
                baseCents: balance.baseCents,
                previousCents: balance.previousCents,
                createdAt: balance.createdAt
            )
        }

        settings = SavedSettings(
            statsPeriod: defaults.object(forKey: SettingsKey.statsPeriod) as? String,
            everydaySpending: defaults.object(forKey: SettingsKey.everydaySpending) as? Bool,
            dueDateReminders: defaults.object(forKey: SettingsKey.dueDateReminders) as? Bool,
            lowBalanceReminders: defaults.object(forKey: SettingsKey.lowBalanceReminders) as? Bool,
            lowBalanceLimit: defaults.object(forKey: SettingsKey.lowBalanceLimit) as? Int,
            reminderDaysBefore: defaults.object(forKey: SettingsKey.reminderDaysBefore) as? Int,
            reminderTime: defaults.object(forKey: SettingsKey.reminderTime) as? Int
        )
    }

    /// Reads a backup file, checking all of it, so a bad one is found before anything is replaced.
    init(data: Data) throws {
        struct Header: Decodable {
            var app: String
            var version: Int
        }
        let decoder = JSONDecoder()
        guard let header = try? decoder.decode(Header.self, from: data), header.app == Self.appName else { throw Problem.notABackup }
        guard header.version <= Self.currentVersion else { throw Problem.tooNew }
        guard let backup = try? decoder.decode(Backup.self, from: data), backup.isSound else { throw Problem.damaged }
        self = backup
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    /// Whether everything in it is something Mint can show.
    private var isSound: Bool {
        // Without a balance there'd be nothing to count from.
        !balances.isEmpty
            && repeats.allSatisfy { Frequency(rawValue: $0.frequency) != nil && EntryKind(rawValue: $0.kind) != nil }
            && entries.allSatisfy { entry in
                EntryKind(rawValue: entry.kind) != nil
                    && entry.amountCents >= 0
                    && entry.repeatIndex.map(repeats.indices.contains) ?? true
            }
    }
}

// MARK: - Putting it back

extension Backup {
    /// Replaces everything in `context` and the settings in `defaults` with what's in the backup, in
    /// one save. If the save fails, everything stays as it was. Can't be undone.
    func restore(into context: ModelContext, defaults: UserDefaults) throws {
        let undoManager = context.undoManager
        undoManager?.disableUndoRegistration()
        defer {
            undoManager?.enableUndoRegistration()
            // Earlier Undo steps would refer to what was replaced.
            undoManager?.removeAllActions()
        }

        do {
            try AppReset.deleteAll(in: context)

            let series = repeats.map(RecurringSeries.init)
            series.forEach(context.insert)
            for saved in entries {
                let entry = Entry(saved)
                context.insert(entry)
                entry.series = saved.repeatIndex.map { series[$0] }
            }
            for saved in balances {
                context.insert(BalanceAdjustment(saved))
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }

        SettingsKey.all.forEach(defaults.removeObject(forKey:))
        let values: [String: Any?] = [
            SettingsKey.statsPeriod: settings.statsPeriod,
            SettingsKey.everydaySpending: settings.everydaySpending,
            SettingsKey.dueDateReminders: settings.dueDateReminders,
            SettingsKey.lowBalanceReminders: settings.lowBalanceReminders,
            SettingsKey.lowBalanceLimit: settings.lowBalanceLimit,
            SettingsKey.reminderDaysBefore: settings.reminderDaysBefore,
            SettingsKey.reminderTime: settings.reminderTime,
        ]
        for case let (key, value?) in values {
            defaults.set(value, forKey: key)
        }
    }
}

private extension Entry {
    convenience init(_ saved: Backup.SavedEntry) {
        self.init(
            kind: EntryKind(rawValue: saved.kind) ?? .spend,
            title: saved.title,
            amountCents: saved.amountCents,
            date: saved.date?.start,
            dueDate: saved.dueDate?.start,
            category: saved.category,
            notes: saved.notes
        )
        createdAt = saved.createdAt
        occurrenceIndex = saved.occurrenceIndex
    }
}

private extension BalanceAdjustment {
    convenience init(_ saved: Backup.SavedBalance) {
        self.init(day: saved.day.start, amountCents: saved.amountCents, baseCents: saved.baseCents, previousCents: saved.previousCents)
        createdAt = saved.createdAt
    }
}

private extension RecurringSeries {
    convenience init(_ saved: Backup.SavedRepeat) {
        let template = Entry(
            kind: EntryKind(rawValue: saved.kind) ?? .spend,
            title: saved.title,
            amountCents: saved.amountCents,
            date: saved.anchorDate?.start,
            dueDate: saved.anchorDueDate?.start,
            category: saved.category,
            notes: saved.notes
        )
        self.init(frequency: Frequency(rawValue: saved.frequency) ?? .monthly, endDate: saved.endDate?.start, first: template)
        anchorIndex = saved.anchorIndex
        nextIndex = saved.nextIndex
    }
}
