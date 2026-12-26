//
//  EntrySuggestionsTests.swift
//  MintTests
//
//  Created by Andy Joe on 12/26/26.
//

import Foundation
import Testing
@testable import Mint

@MainActor
struct EntrySuggestionsTests {
    private func suggestions(_ entries: [(kind: EntryKind, title: String, category: String)]) -> EntrySuggestions {
        EntrySuggestions(entries: entries.map { LedgerEntry(Entry(kind: $0.kind, title: $0.title, amountCents: 100, date: day(2026, 10, 1), category: $0.category)) })
    }

    private var history: EntrySuggestions {
        suggestions([
            (.spend, "Groceries", "Groceries"), (.spend, "groceries ", "Groceries"), (.spend, "Groceries", "Dining"),
            (.spend, "Green tea", "Dining"), (.spend, "Pet grooming", ""), (.spend, "Gas", "Transportation"),
            (.income, "Grant", "Other"),
        ])
    }

    @Test func offersNamesOfTheSameKindAsYouType() {
        #expect(history.names(for: .spend, matching: "gr").map { $0.name.lowercased() } == ["groceries", "green tea", "pet grooming"])
        #expect(history.names(for: .spend, matching: " GRO").count == 2)
        #expect(history.names(for: .income, matching: "gr").map(\.name) == ["Grant"])
        #expect(history.names(for: .spend, matching: "room").isEmpty)
        #expect(history.names(for: .spend, matching: "").isEmpty)
        // Nothing left to fill in.
        #expect(history.names(for: .spend, matching: "gas").isEmpty)
    }

    @Test func knowsTheCategoryANameUsuallyHas() {
        #expect(history.usualCategory(for: .spend, named: "GROCERIES") == "Groceries")
        #expect(history.usualCategory(for: .spend, named: "Pet grooming") == nil)
        #expect(history.usualCategory(for: .income, named: "Groceries") == nil)
        #expect(history.usualCategory(for: .spend, named: "Something new") == nil)
    }

    @Test func offersAFewNamesAtMost() {
        let many = suggestions((0..<20).map { (.spend, "Shop \($0)", "Shopping") })
        #expect(many.names(for: .spend, matching: "sh").count == 6)
    }

    @Test func listsUsedCategoriesFirst() {
        #expect(history.categories(for: .spend).prefix(3) == ["Dining", "Groceries", "Transportation"])
        #expect(Set(history.categories(for: .spend)).isSuperset(of: EntryKind.spend.defaultCategories))
        #expect(history.categories(for: .investment) == EntryKind.investment.defaultCategories)
    }

    @Test func theCategoryFollowsTheNameUntilYouPickOne() {
        var draft = EntryDraft(kind: .spend, today: day(2026, 10, 15))
        draft.fillCategory("Transportation")
        #expect(draft.category == "Transportation")
        // "Gas" turned into "Gas station snacks", which is new.
        draft.fillCategory(nil)
        #expect(draft.category.isEmpty)

        draft.category = "Gifts"
        draft.fillCategory("Transportation")
        #expect(draft.category == "Gifts")
        draft.fillCategory(nil)
        #expect(draft.category == "Gifts")
    }
}
