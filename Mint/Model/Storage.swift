//
//  Storage.swift
//  Mint
//
//  Created by Andy Joe on 12/26/26.
//

import Foundation
import os
import SwiftData

/// Opens Mint's data and keeps copies of it.
@Observable
final class Storage {
    /// Goes up whenever the form the data is stored in changes. Data in an older one is copied
    /// before it's opened, since opening converts it.
    private static let format = 2

    /// `nil` when the data can't be opened. The recovery screen shows until it can.
    private(set) var container: ModelContainer?
    /// `nil` in tests and demo mode, whose data is made up.
    let backups: BackupFolder?

    private let storeURL: URL?
    private let defaults: UserDefaults
    /// So trying again doesn't make another copy.
    private var hasCopiedOldFormat = false
    private let logger = Logger(subsystem: "com.ajoe.Mint", category: "Persistence")

    /// Opens the data at `storeURL`, with Mint's copies in a folder beside it. `nil` keeps
    /// everything in memory.
    init(storeURL: URL?, defaults: UserDefaults) {
        self.storeURL = storeURL
        self.defaults = defaults
        backups = storeURL.map { BackupFolder(url: $0.deletingLastPathComponent().appending(path: "Backups", directoryHint: .isDirectory)) }
        open()
    }

    /// The data for this launch: yours, or sample data in demo mode, or nothing in tests.
    static func forThisLaunch() -> Storage {
        let schema = Schema(AppEnvironment.models)
        let storage = Storage(
            storeURL: AppEnvironment.usesTemporaryData ? nil : ModelConfiguration(schema: schema).url,
            defaults: AppEnvironment.defaults
        )
        if AppEnvironment.isDemo, let context = storage.container?.mainContext {
            SampleData.insert(into: context, today: .now)
            context.saveNow()
        }
        return storage
    }

    /// SQLite keeps recent changes in files beside the database, so they go together.
    private var files: [URL] {
        guard let storeURL else { return [] }
        return ["", "-wal", "-shm"]
            .map { storeURL.deletingLastPathComponent().appending(path: storeURL.lastPathComponent + $0) }
            .filter { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
    }

    /// Opens the data, or tries again.
    func open(now: Date = .now) {
        let schema = Schema(AppEnvironment.models)
        do {
            let configuration: ModelConfiguration
            if let storeURL {
                try FileManager.default.createDirectory(at: storeURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                if defaults.integer(forKey: SettingsKey.dataFormat) < Self.format, !hasCopiedOldFormat, !files.isEmpty {
                    // Without the copy it isn't opened at all.
                    try backups?.saveBeforeUpdating(files, now: now)
                    hasCopiedOldFormat = true
                }
                configuration = ModelConfiguration(schema: schema, url: storeURL)
            } else {
                configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            }
            let container = try ModelContainer(for: schema, configurations: [configuration])
            try OldDates.convert(in: container.mainContext)
            container.mainContext.deleteRemoved()
            defaults.set(Self.format, forKey: SettingsKey.dataFormat)
            self.container = container
        } catch {
            logger.error("Couldn't open the data: \(error.localizedDescription, privacy: .public)")
            container = nil
        }
    }

    // MARK: - Copies

    /// True before there's a balance or anything else to lose.
    var isEmpty: Bool {
        guard let context = container?.mainContext else { return true }
        let balances = try? context.fetchCount(FetchDescriptor(predicate: BalanceAdjustment.notRemoved))
        let entries = try? context.fetchCount(FetchDescriptor(predicate: Entry.notRemoved))
        return balances == 0 && entries == 0
    }

    /// Everything as it is now.
    func backup(now: Date = .now) throws -> Backup {
        guard let container else { throw CocoaError(.fileReadCorruptFile) }
        container.mainContext.saveNow()
        return try Backup(of: container.mainContext, defaults: defaults, now: now)
    }

    /// Every entry and balance as a CSV file.
    func spreadsheet() throws -> Data {
        guard let context = container?.mainContext else { throw CocoaError(.fileReadCorruptFile) }
        return try SpreadsheetExport.csv(
            entries: context.fetch(FetchDescriptor(predicate: Entry.notRemoved)),
            balances: context.fetch(FetchDescriptor(predicate: BalanceAdjustment.notRemoved)),
            ledger: Ledger(checkpoints: [], today: .now)
        )
    }

    /// Keeps a copy for today if there isn't one yet, or brings today's up to date when `isQuitting`.
    func keepDailyCopy(isQuitting: Bool = false, now: Date = .now) {
        guard let backups, !isEmpty else { return }
        let today = CalendarDay(now)
        guard isQuitting || backups.dailyCopies.first?.day != today else { return }
        do {
            try backups.saveDaily(backup(now: now), for: today)
        } catch {
            logger.error("Couldn't keep a copy: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - Restoring

    /// Replaces everything with `backup`, after keeping a copy of what's here. Throws without
    /// changing anything if either can't be done.
    func replaceEverything(with backup: Backup, now: Date = .now) throws {
        guard let container else { return try recover(with: backup, now: now) }
        if !isEmpty {
            try backups?.saveBeforeRestoring(self.backup(now: now))
        }
        try backup.restore(into: container.mainContext, defaults: defaults)
        // An older backup's repeats don't reach a year ahead of today.
        Scheduler.extendAll(in: container.mainContext, today: now)
    }

    /// Starts again from `backup`, or from nothing, when the data can't be opened. The files that
    /// couldn't be opened are kept with Mint's copies.
    func recover(with backup: Backup?, now: Date = .now) throws {
        guard container == nil, let backups else { return }
        if !files.isEmpty {
            try backups.moveUnreadable(files, now: now)
        }
        open(now: now)
        guard container != nil else { throw CocoaError(.fileReadCorruptFile) }
        if let backup {
            try replaceEverything(with: backup, now: now)
        }
    }
}
