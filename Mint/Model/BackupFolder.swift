//
//  BackupFolder.swift
//  Mint
//
//  Created by Andy Joe on 12/26/26.
//

import Foundation

/// Where Mint keeps its own copies of your data: one for each of the last days it was used, and
/// one from before anything that replaced everything.
struct BackupFolder {
    /// How many days' copies to keep.
    static let dailyLimit = 14

    let url: URL

    struct DailyCopy: Equatable {
        var day: CalendarDay
        var url: URL
    }

    /// Newest first.
    var dailyCopies: [DailyCopy] {
        let files = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []
        return files
            .compactMap { file in
                let name = file.lastPathComponent
                guard name.hasPrefix("Mint "), name.hasSuffix(".json"),
                      let day = CalendarDay(text: String(name.dropFirst(5).dropLast(5)))
                else { return nil }
                return DailyCopy(day: day, url: file)
            }
            .sorted { $0.day > $1.day }
    }

    /// Saves the copy for `day`, replacing an earlier one from that day, and lets the oldest go.
    func saveDaily(_ backup: Backup, for day: CalendarDay) throws {
        try save(backup, as: "Mint \(day.text).json")
        for old in dailyCopies.dropFirst(Self.dailyLimit) {
            try? FileManager.default.removeItem(at: old.url)
        }
    }

    /// Saves what's about to be replaced by another backup.
    func saveBeforeRestoring(_ backup: Backup) throws {
        try save(backup, as: "Before restoring, \(Self.stamp(backup.savedAt)).json")
    }

    /// Copies the files of a database that's about to change form.
    func saveBeforeUpdating(_ files: [URL], now: Date) throws {
        let folder = try newFolder(named: "Before updating", now)
        do {
            for file in files {
                try FileManager.default.copyItem(at: file, to: folder.appending(path: file.lastPathComponent))
            }
        } catch {
            // Part of a database is no use, and could pass for all of it.
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    /// Moves the files of a database Mint can't open in here, out of the way of a new one.
    func moveUnreadable(_ files: [URL], now: Date) throws {
        let folder = try newFolder(named: "Data Mint couldn't open", now)
        for file in files {
            try FileManager.default.moveItem(at: file, to: folder.appending(path: file.lastPathComponent))
        }
    }

    /// Throws if it's already there, so nothing in it can be overwritten.
    private func newFolder(named name: String, _ now: Date) throws -> URL {
        let folder = url.appending(path: "\(name), \(Self.stamp(now))", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        return folder
    }

    func removeAll() {
        try? FileManager.default.removeItem(at: url)
    }

    private func save(_ backup: Backup, as name: String) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try backup.encoded().write(to: url.appending(path: name), options: .atomic)
    }

    /// "2026-12-26 at 14.03.22". File names can't have colons.
    private static func stamp(_ date: Date) -> String {
        let time = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
        return CalendarDay(date).text + String(format: " at %02d.%02d.%02d", time.hour ?? 0, time.minute ?? 0, time.second ?? 0)
    }
}
