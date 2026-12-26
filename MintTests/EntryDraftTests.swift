//
//  EntryDraftTests.swift
//  MintTests
//
//  Created by Andy Joe on 10/2/26.
//

import Foundation
import Testing
@testable import Mint

@MainActor
struct EntryDraftTests {
    let today = day(2026, 10, 15)

    @Test func newSpendingStartsPaidToday() {
        let purchase = EntryDraft(kind: .spend, today: today)
        #expect(purchase.status(today: today) == .paid)
        #expect(purchase.makeEntry().date == today)

        // The Overview's Add a Bill button.
        let bill = EntryDraft.bill(today: today)
        #expect(bill.kind == .spend)
        #expect(bill.status(today: today) == .unpaid)
    }

    @Test(arguments: [EntryKind.income, .investment, .subsidy])
    func otherKindsStartUnpaid(kind: EntryKind) {
        var draft = EntryDraft(kind: kind, today: today)
        #expect(draft.status(today: today) == .unpaid)
        draft.hasDate = true
        #expect(draft.status(today: today) == .paid)
        draft.date = day(2026, 10, 20)
        #expect(draft.status(today: today) == .scheduled)
    }

    @Test func startingStatusFollowsTheKindAndDueDate() {
        var draft = EntryDraft(kind: .spend, today: today)
        // Something with a due date is a bill still to be paid.
        draft.hasDueDate = true
        #expect(draft.status(today: today) == .unpaid)
        draft.hasDueDate = false
        #expect(draft.status(today: today) == .paid)

        draft.kind = .income
        #expect(draft.status(today: today) == .unpaid)
        draft.kind = .spend
        #expect(draft.status(today: today) == .paid)

        // A repeat keeps its date to count from, or it couldn't be saved.
        draft.frequency = .monthly
        draft.kind = .income
        #expect(draft.canRepeat)
    }

    @Test func aStatusOrDateYouPickStays() {
        var unpaid = EntryDraft(kind: .spend, today: today)
        unpaid.setStatus(.unpaid, today: today)
        unpaid.kind = .income
        unpaid.kind = .spend
        #expect(unpaid.status(today: today) == .unpaid)

        var paidYesterday = EntryDraft(kind: .spend, today: today)
        paidYesterday.date = day(2026, 10, 14)
        paidYesterday.kind = .income
        paidYesterday.hasDueDate = true
        #expect(paidYesterday.status(today: today) == .paid)
        #expect(paidYesterday.date == day(2026, 10, 14))
    }

    /// Opening an entry, or changing its kind or due date, must never change whether it's paid.
    @Test func existingEntriesKeepTheirStatus() {
        let entries = [
            Entry(kind: .spend, title: "Phone bill", amountCents: 65_00, date: nil, dueDate: day(2026, 10, 18)),
            Entry(kind: .spend, title: "Pay back Alex", amountCents: 45_00, date: nil),
            Entry(kind: .spend, title: "Groceries", amountCents: 80_00, date: day(2026, 10, 3)),
            Entry(kind: .income, title: "Invoice", amountCents: 800_00, date: nil, dueDate: day(2026, 10, 30)),
        ]
        for entry in entries {
            var draft = EntryDraft(entry: entry, today: today)
            #expect(draft.makeEntry().date == entry.date, "\(entry.title)")
            #expect(draft.makeEntry().dueDate == entry.dueDate, "\(entry.title)")

            draft.kind = entry.kind == .spend ? .income : .spend
            draft.hasDueDate.toggle()
            #expect(draft.makeEntry().date == entry.date, "\(entry.title)")
        }
    }

    @Test func switchingStatusMovesDatesThatNoLongerFit() {
        var draft = EntryDraft(kind: .spend, today: today)
        draft.setStatus(.scheduled, today: today)
        #expect(draft.date == day(2026, 10, 16))

        draft.date = day(2026, 11, 1)
        draft.setStatus(.paid, today: today)
        #expect(draft.date == today)

        draft.date = day(2026, 10, 3)
        draft.setStatus(.paid, today: today)
        #expect(draft.date == day(2026, 10, 3))

        draft.setStatus(.unpaid, today: today)
        #expect(!draft.hasDate)
        draft.setStatus(.paid, today: today)
        #expect(draft.hasDate && draft.date == day(2026, 10, 3))
    }

    @Test func needsATitleAndAPositiveAmount() {
        var draft = EntryDraft.bill(today: today)
        #expect(!draft.isValid)
        draft.title = "  Lunch "
        draft.amountText = "0"
        #expect(!draft.isValid)
        draft.amountText = "12.40"
        #expect(draft.isValid)

        draft.frequency = .monthly
        #expect(!draft.canRepeat)
        draft.hasDueDate = true
        #expect(draft.canRepeat)
        #expect(draft.repeatStart == today)
    }

    @Test func applyingTrimsTextAndClearsTurnedOffDates() {
        var draft = EntryDraft(kind: .income, today: today)
        draft.title = " Paycheck "
        draft.amountText = "$2,000"
        draft.notes = "  "
        let entry = draft.makeEntry()
        #expect(entry.title == "Paycheck")
        #expect(entry.amountCents == 2_000_00)
        #expect(entry.kind == .income)
        #expect(entry.date == nil)
        #expect(entry.dueDate == nil)
        #expect(entry.notes.isEmpty)
    }

    /// Closing the status popover without changing anything mustn't leave something to undo.
    @Test func knowsWhenTheDatesHaveChanged() {
        let entry = Entry(kind: .spend, title: "Rent", amountCents: 1_500_00, date: nil, dueDate: day(2026, 10, 20))
        var draft = EntryDraft(entry: entry, today: today)
        #expect(!draft.changesDates(of: entry))
        draft.setStatus(.scheduled, today: today)
        #expect(draft.changesDates(of: entry))
        draft.setStatus(.unpaid, today: today)
        #expect(!draft.changesDates(of: entry))
        draft.dueDate = day(2026, 10, 21)
        #expect(draft.changesDates(of: entry))
        draft.applyDates(to: entry)
        #expect(entry.date == nil && entry.dueDate == day(2026, 10, 21) && !draft.changesDates(of: entry))
    }

    @Test func roundTripsAnEntry() {
        let entry = Entry(kind: .investment, title: "Index fund", amountCents: 400_25, date: day(2026, 10, 20), dueDate: day(2026, 10, 25), category: "Retirement")
        let draft = EntryDraft(entry: entry, today: today)
        #expect(draft.amountCents == 400_25)
        #expect(draft.hasDate && draft.hasDueDate)
        #expect(draft.frequency == nil)

        let copy = draft.makeEntry()
        #expect(copy.date == entry.date)
        #expect(copy.dueDate == entry.dueDate)
        #expect(copy.category == "Retirement")
        #expect(copy.kind == .investment)
    }

    /// Editing an entry somewhere else must not move the dates you didn't touch, even if the Mac
    /// changes time zone while the editor is open.
    @Test func editingInAnotherTimeZoneKeepsTheDays() throws {
        let entry = Entry(kind: .spend, title: "Rent", amountCents: 1_500_00, date: nil)
        var draft = EntryDraft(entry: entry, today: today)
        inTimeZone("America/New_York") {
            entry.date = day(2026, 10, 20)
            entry.dueDate = day(2026, 10, 25)
            draft = EntryDraft(entry: entry, today: day(2026, 10, 15))
            draft.title = "Rent (new)"
        }
        for zone in ["America/Los_Angeles", "Asia/Tokyo"] {
            inTimeZone(zone) {
                #expect(draft.date == day(2026, 10, 20), "\(zone)")
                draft.apply(to: entry)
                #expect(entry.date == day(2026, 10, 20) && entry.dueDate == day(2026, 10, 25), "\(zone)")
            }
        }
        inTimeZone("Asia/Tokyo") {
            draft.date = day(2026, 10, 22)
            draft.apply(to: entry)
        }
        #expect(entry.date == day(2026, 10, 22))
    }
}
