//
//  EntrySuggestions.swift
//  Mint
//
//  Created by Andy Joe on 12/26/26.
//

import Foundation

/// Names and categories from past entries, offered while typing in the entry editor.
struct EntrySuggestions {
    /// A name used before, and the category it usually goes under (blank if it has none).
    struct Name: Hashable {
        var name: String
        var category: String
    }

    /// The most names to offer at once.
    private static let nameLimit = 6

    private let categories: [EntryKind: [String]]
    private let names: [EntryKind: [Name]]

    init(entries: [LedgerEntry]) {
        let byKind = Dictionary(grouping: entries, by: \.kind)
        categories = byKind.mapValues { Self.mostUsed($0.map(\.category).filter { !$0.isEmpty }) }
        names = byKind.mapValues { Self.names(of: $0) }
    }

    /// Categories for `kind`: ones in use, most used first, then the usual ones not used yet.
    func categories(for kind: EntryKind) -> [String] {
        let used = categories[kind] ?? []
        return used + kind.defaultCategories.filter { !used.contains($0) }
    }

    /// Names for `kind` with a word starting with `text`: those that start with it first, then the
    /// ones added most often. Leaves out `text` itself, since there'd be nothing left to fill in.
    func names(for kind: EntryKind, matching text: String) -> [Name] {
        let typed = Self.key(text)
        guard !typed.isEmpty else { return [] }
        var starting: [Name] = []
        var containing: [Name] = []
        for name in names[kind] ?? [] {
            let key = Self.key(name.name)
            if key == typed { continue }
            if key.hasPrefix(typed) {
                starting.append(name)
            } else if key.contains(" " + typed) {
                containing.append(name)
            }
        }
        return Array((starting + containing).prefix(Self.nameLimit))
    }

    /// The category an entry called `name` usually goes under. `nil` if the name is new or never had one.
    func usualCategory(for kind: EntryKind, named name: String) -> String? {
        let key = Self.key(name)
        return names[kind]?.first { Self.key($0.name) == key && !$0.category.isEmpty }?.category
    }

    /// Ignores capitals, accents and stray spaces, so "groceries " and "Groceries" are one name.
    private static func key(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// Each name once, spelled as it was last time, the ones typed most often first. Repeats fill
    /// themselves in, so they come last.
    private static func names(of entries: [LedgerEntry]) -> [Name] {
        let newestFirst = entries.sorted { $0.createdAt > $1.createdAt }
        var counts: [Name: Int] = [:]
        for group in Dictionary(grouping: newestFirst, by: { key($0.title) }).values {
            let title = group[0].title.trimmingCharacters(in: .whitespacesAndNewlines)
            let category = mostUsed(group.map(\.category).filter { !$0.isEmpty }).first ?? ""
            counts[Name(name: title, category: category)] = group.count { !$0.isRepeating }
        }
        return counts.keys.sorted { first, second in
            let (firstCount, secondCount) = (counts[first] ?? 0, counts[second] ?? 0)
            return firstCount != secondCount ? firstCount > secondCount : first.name < second.name
        }
    }

    /// The different texts in `texts`, most common first.
    private static func mostUsed(_ texts: [String]) -> [String] {
        var counts: [String: Int] = [:]
        for text in texts { counts[text, default: 0] += 1 }
        return counts.keys.sorted { first, second in
            let (firstCount, secondCount) = (counts[first] ?? 0, counts[second] ?? 0)
            return firstCount != secondCount ? firstCount > secondCount : first < second
        }
    }
}
