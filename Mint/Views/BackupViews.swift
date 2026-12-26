//
//  BackupViews.swift
//  Mint
//
//  Created by Andy Joe on 12/26/26.
//

import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Backing up, restoring and exporting: the file panels and what's asked first. Used by the File
/// menu, Settings, and the welcome and recovery screens.
struct BackupActions {
    let storage: Storage
    let app: AppModel

    /// Saves everything to a file you choose.
    func backUp() {
        withPanel { window in
            guard let url = await fileToSave("Mint Backup", as: .json, window) else { return }
            try storage.backup().encoded().write(to: url, options: .atomic)
        }
    }

    /// Saves every entry and balance to a CSV file you choose.
    func exportSpreadsheet() {
        withPanel { window in
            guard let url = await fileToSave("Mint", as: .commaSeparatedText, window) else { return }
            try storage.spreadsheet().write(to: url, options: .atomic)
        }
    }

    /// Replaces everything with a backup you choose.
    func restore() {
        withPanel { window in
            let panel = NSOpenPanel()
            panel.allowedContentTypes = [.json]
            panel.message = "Choose a backup to restore."
            panel.prompt = "Restore"
            // Mint's own copies are the likeliest ones to want.
            panel.directoryURL = storage.backups?.url
            guard await panel.beginSheetModal(for: window) == .OK, let url = panel.url else { return }
            try await restore(Backup(data: Data(contentsOf: url)), window)
        }
    }

    /// Restores one of Mint's own copies.
    func restore(_ copy: BackupFolder.DailyCopy) {
        withPanel { window in
            try await restore(Backup(data: Data(contentsOf: copy.url)), window)
        }
    }

    /// Starts with nothing when the data can't be opened.
    func startOver() {
        withPanel { window in
            let alert = NSAlert()
            alert.messageText = "Start with an empty Mint?"
            alert.informativeText = "Mint keeps the files it can't open, in case they can be repaired."
            alert.addButton(withTitle: "Start Over")
            alert.addButton(withTitle: "Cancel")
            guard await alert.beginSheetModal(for: window) == .alertFirstButtonReturn else { return }
            try storage.recover(with: nil)
        }
    }

    private func restore(_ backup: Backup, _ window: NSWindow) async throws {
        // On the welcome and recovery screens there's nothing to replace.
        if !storage.isEmpty {
            let alert = NSAlert()
            alert.messageText = "Restore your data from \(DayText.full(backup.savedAt))?"
            alert.informativeText = """
                This replaces everything in Mint, settings included, with the \(backup.entries.count) entries in this backup. \
                Mint keeps a copy of what you have now with its own backups.
                """
            alert.addButton(withTitle: "Restore")
            alert.addButton(withTitle: "Cancel")
            guard await alert.beginSheetModal(for: window) == .alertFirstButtonReturn else { return }
        }
        try storage.replaceEverything(with: backup)
        app.reset()
    }

    private func fileToSave(_ name: String, as type: UTType, _ window: NSWindow) async -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [type]
        panel.nameFieldStringValue = "\(name) \(CalendarDay(.now).text)"
        return await panel.beginSheetModal(for: window) == .OK ? panel.url : nil
    }

    /// Runs `work` in a sheet on Mint's window, with the menus off until it's done, and says so if
    /// something goes wrong.
    private func withPanel(_ work: @escaping (NSWindow) async throws -> Void) {
        guard !app.hasSheet, let window = NSApp.mainWindow ?? NSApp.windows.first(where: { $0.isVisible && $0.canBecomeMain }) else { return }
        app.isChoosingFile = true
        Task {
            defer { app.isChoosingFile = false }
            do {
                try await work(window)
            } catch {
                await NSAlert(error: error).beginSheetModal(for: window)
            }
        }
    }
}

/// File ▸ Back Up, Restore from Backup and Export CSV.
struct BackupCommands: Commands {
    let app: AppModel
    let storage: Storage

    var body: some Commands {
        let actions = BackupActions(storage: storage, app: app)
        CommandGroup(replacing: .importExport) {
            Button("Back Up…") { actions.backUp() }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(!app.isBrowsing)
            // Also works on the welcome and recovery screens.
            Button("Restore from Backup…") { actions.restore() }
                .keyboardShortcut("o", modifiers: [.command, .shift])
                .disabled(app.hasSheet)
            Button("Export CSV…") { actions.exportSpreadsheet() }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(!app.isBrowsing)
        }
    }
}

/// Fills the window when Mint's data can't be opened, with ways to get going again.
struct RecoveryView: View {
    let storage: Storage

    @Environment(AppModel.self) private var app

    var body: some View {
        let actions = BackupActions(storage: storage, app: app)
        VStack(alignment: .leading, spacing: 22) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 80, height: 80)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                Text("Mint can't open your data")
                    .font(.system(.title, design: .rounded).bold())
                Text("Nothing has been deleted, and Mint keeps the files it can't open whatever you choose.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 12) {
                if let copy = storage.backups?.dailyCopies.first {
                    Button("Restore Copy from \(DayText.short(copy.day.date(), today: .now))") { actions.restore(copy) }
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.borderedProminent)
                }
                Button("Try Again") { storage.open() }
                    .buttonStyle(.bordered)
            }
            .buttonBorderShape(.capsule)
            .controlSize(.large)

            HStack(spacing: 20) {
                Button("Choose a Backup…") { actions.restore() }
                Button("Start Over…") { actions.startOver() }
            }
            .buttonStyle(.accentLink)
        }
        .padding(32)
        .frame(width: 440)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .frame(minWidth: 760, minHeight: 520)
        .background(Color(nsColor: .windowBackgroundColor))
        .toolbar(removing: .title)
        .onAppear { app.isSettingUp = true }
    }
}
