//
//  ShortcutsView.swift
//  Mint
//
//  Created by Andy Joe on 10/2/26.
//

import SwiftUI

/// Help ▸ Keyboard Shortcuts: every shortcut, grouped by where it works.
struct ShortcutsView: View {
    static let windowID = "shortcuts"

    private struct ShortcutGroup: Identifiable {
        let title: String
        /// Several keys are either alternatives or, like "Next or previous", listed in the order the action names them.
        let shortcuts: [(action: String, keys: [String])]
        var id: String { title }
    }

    /// Two columns, so it fits on a small screen.
    private let columns: [[ShortcutGroup]] = [[
        ShortcutGroup(title: "Anywhere", shortcuts: [
            ("New entry", ["⌘N"]),
            ("Adjust balance", ["⇧⌘B"]),
            ("Overview, Transactions, Statistics, Repeats", ["⌘1", "⌘2", "⌘3", "⌘4"]),
            ("Next or previous tab", ["⇧⌘]", "⇧⌘[", "⌥⌘→", "⌥⌘←", "⌃⇥", "⌃⇧⇥"]),
            ("Search", ["⌘F"]),
            ("Go from search to the results", ["↩"]),
            ("Undo or redo", ["⌘Z", "⇧⌘Z"]),
            ("Back up", ["⇧⌘S"]),
            ("Restore from a backup", ["⇧⌘O"]),
            ("Export a CSV file", ["⇧⌘E"]),
            ("Settings", ["⌘,"]),
            ("These shortcuts", ["⌘?"]),
        ]),
        ShortcutGroup(title: "Statistics", shortcuts: [
            ("Switch between Month, Year and All Time", ["←", "→"]),
            ("Next or previous month or year", ["⌘]", "⌘["]),
        ]),
        ShortcutGroup(title: "Repeats", shortcuts: [
            ("New repeat", ["⌘N"]),
            ("Change it from the next one on", ["↩", "⌘O"]),
            ("Delete it from the next one on", ["⌫", "⌘⌫"]),
        ]),
    ], [
        ShortcutGroup(title: "Overview and Transactions", shortcuts: [
            ("Next or previous entry", ["↓", "↑"]),
            ("First or last entry", ["⌘↑", "⌘↓"]),
            ("Edit", ["↩", "⌘O"]),
            ("Change status and dates", ["Space", "⌘I"]),
            ("Mark as paid, or unpaid", ["⇧⌘C"]),
            ("Duplicate", ["⌘D"]),
            ("Delete", ["⌫", "⌘⌫"]),
            ("Delete this and future repeats", ["⌥⌘⌫"]),
            ("Clear the selection", ["Esc"]),
            ("Next or previous filter, in Transactions", ["→", "←"]),
        ]),
        ShortcutGroup(title: "Adding or editing an entry", shortcuts: [
            ("Spend, Income, Investment, Subsidy", ["⌘1", "⌘2", "⌘3", "⌘4"]),
            ("Next or previous field", ["⇥", "⇧⇥"]),
            ("Change the status, once it's selected", ["→", "←"]),
            ("Add or remove the due date", ["⇧⌘D"]),
            ("Save", ["↩"]),
            ("Cancel", ["Esc"]),
            ("Delete", ["⌘⌫"]),
        ]),
    ]]

    var body: some View {
        HStack(alignment: .top, spacing: 48) {
            ForEach(columns, id: \.first?.id) { column($0) }
        }
        .padding(28)
        .fixedSize()
    }

    /// One grid for all of a column's groups, so the keys line up all the way down.
    private func column(_ groups: [ShortcutGroup]) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 28, verticalSpacing: 8) {
            ForEach(groups) { group in
                GridRow {
                    Text(group.title)
                        .font(.system(.headline, design: .rounded))
                        .padding(.top, group.id == groups.first?.id ? 0 : 16)
                        .gridCellColumns(2)
                        .accessibilityAddTraits(.isHeader)
                }
                ForEach(group.shortcuts, id: \.action) { shortcut in
                    GridRow {
                        Text(shortcut.action)
                            .foregroundStyle(.secondary)
                        HStack(spacing: 4) {
                            ForEach(shortcut.keys, id: \.self) { keys in
                                Text(keys)
                                    .font(.system(.callout, design: .rounded).weight(.semibold))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .frame(minWidth: 26)
                                    .background(Color.primary.opacity(0.07), in: .rect(cornerRadius: 6, style: .continuous))
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
