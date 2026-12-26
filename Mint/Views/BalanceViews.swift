//
//  BalanceViews.swift
//  Mint
//
//  Created by Andy Joe on 10/2/26.
//

import SwiftData
import SwiftUI

/// The large amount field, with currency symbol, for typing in a balance.
private struct BigAmountField: View {
    let title: String
    @Binding var text: String
    var isFocused: FocusState<Bool>.Binding

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(Money.currencySymbol)
                .foregroundStyle(.secondary)
            TextField(title, text: $text, prompt: Text(Money.typingExample(0)))
                .textFieldStyle(.plain)
                .focused(isFocused)
        }
        .font(.system(size: 40, weight: .bold, design: .rounded))
        .monospacedDigit()
    }
}

/// Sets the starting balance. Shown whenever there's no balance yet: on first launch and after a reset.
struct WelcomeView: View {
    @Environment(AppModel.self) private var app
    @Environment(Storage.self) private var storage: Storage?
    @Environment(\.modelContext) private var context

    @State private var amountText = ""
    @State private var asOf = CalendarDay(.now)
    @FocusState private var isAmountFocused: Bool

    private var amountCents: Int? {
        Money.parseSignedCents(amountText)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 80, height: 80)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                Text("Welcome to Mint")
                    .font(.system(.title, design: .rounded).bold())
                Text("What's in your bank account right now?")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }

            BigAmountField(title: "Current balance", text: $amountText, isFocused: $isAmountFocused)

            DatePicker("As of", selection: $asOf.start, in: ...Date.now, displayedComponents: .date)
                .fixedSize()

            HStack(spacing: 20) {
                Button("Get Started", action: finish)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                    .disabled(amountCents == nil)
                if let storage {
                    Button("Restore from Backup…") { BackupActions(storage: storage, app: app).restore() }
                        .buttonStyle(.accentLink)
                }
            }
        }
        .padding(32)
        .frame(width: 440)
        .onAppear { isAmountFocused = true }
    }

    private func finish() {
        guard let cents = amountCents else { return }
        BalanceAdjustment.setStartingBalance(cents, on: asOf.start, in: context)
    }
}

/// Sets the balance to what the bank showed on any day up to today, as a manual adjustment
/// the balance then counts from.
struct AdjustBalanceView: View {
    let ledger: Ledger
    let entries: [Entry]
    let adjustments: [BalanceAdjustment]

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var amountText: String
    /// Not a `Date`, so it stays put if the Mac changes time zone while this is open.
    @State private var day: CalendarDay
    @FocusState private var isAmountFocused: Bool

    init(ledger: Ledger, entries: [Entry], adjustments: [BalanceAdjustment]) {
        self.ledger = ledger
        self.entries = entries
        self.adjustments = adjustments
        self._amountText = State(initialValue: Money.editingText(fromCents: ledger.currentBalance(entries)))
        self._day = State(initialValue: CalendarDay(ledger.today, calendar: ledger.calendar))
    }

    private var amountCents: Int? {
        Money.parseSignedCents(amountText)
    }

    /// Balances on or after the chosen day, which this one replaces.
    private var replaced: [BalanceAdjustment] {
        adjustments.filter { ledger.day($0.day) >= ledger.day(day.start) }
    }

    /// What the new balance is compared against; the adjustment records the same number.
    private var previousCents: Int? {
        BalanceAdjustment.previousCents(on: day.start, keeping: adjustments, entries: entries, ledger: ledger)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Adjust Balance")
                    .font(.system(.title2, design: .rounded).bold())
                Text("Enter what your bank shows.")
                    .foregroundStyle(.secondary)
            }

            BigAmountField(title: "Bank balance", text: $amountText, isFocused: $isAmountFocused)

            DatePicker("As of", selection: $day.start, in: ...ledger.today, displayedComponents: .date)
                .fixedSize()

            VStack(spacing: 8) {
                HStack {
                    // The comparison leaves out balances being replaced.
                    Text(replaced.isEmpty ? "Mint shows" : "Mint shows without \(replaced.count == 1 ? "it" : "them")")
                    Spacer()
                    Text(previousCents.map { Money.format($0) } ?? "—")
                        .monospacedDigit()
                }
                HStack {
                    Text("Change")
                    Spacer()
                    if let amountCents, let previousCents {
                        let change = amountCents - previousCents
                        Text(Money.format(change, showPlus: true))
                            .monospacedDigit()
                            .foregroundStyle(Theme.signed(change))
                    } else if amountCents != nil {
                        Text("New starting balance")
                            .foregroundStyle(.secondary)
                    } else {
                        Text("—").foregroundStyle(.secondary)
                    }
                }
                .fontWeight(.semibold)
            }
            .padding(14)
            .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                if !replaced.isEmpty {
                    Label(replacedMessage, systemImage: "arrow.triangle.2.circlepath")
                        .foregroundStyle(Theme.scheduledText)
                }
                Text("Anything already paid on or before this date is treated as part of this amount. Anything after it changes the balance from here.")
                    .foregroundStyle(.secondary)
            }
            .font(.caption)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(28)
        .frame(width: 420)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Adjust", action: save)
                    .disabled(amountCents == nil)
            }
        }
        .onAppear { isAmountFocused = true }
    }

    private var replacedMessage: String {
        if replaced.count == 1, let only = replaced.first {
            return "Replaces your \(only.title.lowercased()) from \(DayText.full(only.day))."
        }
        return "Replaces \(replaced.count) balances set on or after this date."
    }

    private func save() {
        guard let amountCents else { return }
        BalanceAdjustment.record(amountCents, on: day.start, replacing: adjustments, entries: entries, ledger: ledger, in: context)
        context.undoManager?.setActionName("Adjust Balance")
        context.saveNow()
        dismiss()
    }
}

/// The Settings window: the balance, the forecast, reminders, backups, and a way to start over.
struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(Storage.self) private var storage
    @Environment(\.modelContext) private var context
    @Query(filter: Entry.notRemoved, sort: \Entry.createdAt) private var entries: [Entry]
    /// Newest first.
    @Query(filter: BalanceAdjustment.notRemoved, sort: [
        SortDescriptor(\BalanceAdjustment.dayNumber, order: .reverse),
        SortDescriptor(\BalanceAdjustment.createdAt, order: .reverse),
    ])
    private var adjustments: [BalanceAdjustment]
    @AppStorage(SettingsKey.everydaySpending) private var expectsEverydaySpending = true

    @State private var pendingDeletion: BalanceAdjustment?
    @State private var isConfirmingReset = false

    /// "starting balance" or "manual adjustment", for the delete dialog. The balance can be
    /// replaced while the dialog is open, so check it still exists.
    private var pendingTitle: String {
        guard let pendingDeletion, !pendingDeletion.isGone else { return "balance" }
        return pendingDeletion.title.lowercased()
    }

    private var ledger: Ledger {
        Ledger(checkpoints: adjustments.map(\.checkpoint), today: .now)
    }

    var body: some View {
        @Bindable var app = app
        Form {
            balanceSection
            forecastSection
            ReminderSettingsSection()
            dataSection
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 500)
        .sheet(isPresented: Binding(
            get: { app.isAdjustingBalance(in: .settings) },
            set: { app.setAdjustingBalance($0, in: .settings) }
        )) {
            AdjustBalanceView(ledger: ledger, entries: entries, adjustments: adjustments)
        }
        .confirmationDialog(
            "Delete this \(pendingTitle)?",
            isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let pendingDeletion, !pendingDeletion.isGone {
                    BalanceAdjustment.delete(pendingDeletion, from: adjustments, in: context)
                }
                pendingDeletion = nil
            }
            Button("Cancel", role: .cancel) { pendingDeletion = nil }
        } message: {
            Text(pendingDeletion?.isGone == false && pendingDeletion?.isStartingBalance == true
                ? "The next balance becomes your starting balance."
                : "Your balance will count from the one before it.")
        }
        .alert("Reset Mint?", isPresented: $isConfirmingReset) {
            Button("Erase Everything", role: .destructive) {
                // Close any open editor or sheet first, so nothing shows deleted entries.
                app.reset()
                AppReset.eraseAll(in: context, defaults: AppEnvironment.defaults, backups: storage.backups)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("All of your entries, repeating entries, balances and settings will be permanently deleted, along with Mint's own copies of them. This can't be undone. Backups you saved yourself aren't touched.")
        }
    }

    /// What your balance is now, a way to set it to what the bank shows, and every balance set before.
    private var balanceSection: some View {
        Section {
            LabeledContent {
                HStack(spacing: 12) {
                    if !adjustments.isEmpty {
                        Text(Money.format(ledger.currentBalance(entries)))
                            .monospacedDigit()
                    }
                    Button("Adjust…") { app.adjustingBalance = .settings }
                        // Not while the main window is setting up, editing an entry or adjusting.
                        .disabled(!app.isBrowsing)
                        .help("Set your balance to what your bank shows (⇧⌘B)")
                }
            } label: {
                Text("Current balance")
                if let latest = adjustments.first {
                    // Your balance counts from the most recent one.
                    Text("Last set \(DayText.full(latest.day)).")
                }
            }

            if !adjustments.isEmpty {
                DisclosureGroup("History") {
                    ForEach(adjustments) { adjustment in
                        historyRow(adjustment)
                    }
                }
            }
        } header: {
            Text("Balance")
        }
    }

    /// Whether the forecast counts everyday spending, and how much that is.
    private var forecastSection: some View {
        let weekly = ledger.usualWeekOfEverydaySpending(entries)
        return Section("Forecast") {
            Toggle(isOn: $expectsEverydaySpending) {
                Text("Everyday spending")
                Text(weekly > 0
                    ? "Expect about \(Money.rounded(weekly)) a week, going by your last \(Ledger.everydayWeeks) weeks."
                    : "Starts once you've added purchases for \(Ledger.everydayMinimumWeeks) weeks.")
            }
        }
    }

    private var dataSection: some View {
        Section("Your data") {
            LabeledContent {
                HStack(spacing: 8) {
                    let actions = BackupActions(storage: storage, app: app)
                    Button("Back Up…") { actions.backUp() }
                    Button("Restore…") { actions.restore() }
                }
                .disabled(!app.isBrowsing)
            } label: {
                Text("Backups")
                Text("Mint also keeps its own for the last \(BackupFolder.dailyLimit) days you used it.")
            }
            LabeledContent {
                Button("Reset…", role: .destructive) { isConfirmingReset = true }
            } label: {
                Text("Start over")
                Text("Erases every entry, balance and setting, and Mint's own backups.")
            }
        }
    }

    private func historyRow(_ adjustment: BalanceAdjustment) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(adjustment.title)
                Text(DayText.full(adjustment.day))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Money.format(adjustment.amountCents))
                    .monospacedDigit()
                if let change = adjustment.changeCents {
                    Text(Money.format(change, showPlus: true))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            // The only balance can't be deleted; there'd be nothing to count from.
            if adjustments.count > 1 {
                Button("Delete", systemImage: "trash") {
                    pendingDeletion = adjustment
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Delete")
            }
        }
    }
}
