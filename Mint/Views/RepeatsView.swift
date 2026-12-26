//
//  RepeatsView.swift
//  Mint
//
//  Created by Andy Joe on 12/26/26.
//

import SwiftData
import SwiftUI

/// Rent, paychecks, subscriptions and everything else that repeats, once each, with what it all
/// comes to in a month.
struct RepeatsView: View {
    let entries: [LedgerEntry]
    let ledger: Ledger

    @Environment(AppModel.self) private var app
    @State private var selection = RowSelection()

    /// Money out first, since that's what the total at the top is about.
    private static let kinds: [EntryKind] = [.spend, .investment, .income, .subsidy]

    var body: some View {
        let repeats = RepeatSummary.all(in: entries, ledger: ledger)
        let totals = RepeatSummary.monthlyTotals(repeats)
        let byKind = Dictionary(grouping: repeats, by: \.kind)

        Page {
            VStack(alignment: .leading, spacing: 26) {
                if repeats.isEmpty {
                    ContentUnavailableView {
                        Label("No Repeats", systemImage: "repeat")
                    } description: {
                        Text("Add rent, paychecks and subscriptions to see what they come to in a month.")
                    } actions: {
                        Button("Add a Repeat") { app.editor = app.newEntry }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 40)
                } else {
                    MonthlyCostsPanel(totals: totals)
                }

                ForEach(Self.kinds) { kind in
                    if let repeats = byKind[kind] {
                        TitledSection(kind.pluralTitle) {
                            Text("\(Money.format(totals[kind])) a month")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        } content: {
                            RowCard(items: repeats, id: \.id) { item in
                                RepeatRowView(item: item, ledger: ledger)
                            }
                        }
                    }
                }
            }
        }
        .keyboardRows(
            Self.kinds.flatMap { byKind[$0] ?? [] }.map(\.next.entry),
            selection: selection, ledger: ledger, actsOnRepeats: true
        )
    }
}

/// What repeating costs come to in a month, and how much of the money that comes in every month
/// they and investments take.
private struct MonthlyCostsPanel: View {
    let totals: Totals

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Fixed costs a month")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                MoneyText(cents: totals.spending, size: 38)
                if totals.moneyIn > 0 || totals.investments > 0 {
                    breakdown
                        .foregroundStyle(.secondary)
                        .font(.callout)
                        .monospacedDigit()
                        .lineLimit(1)
                }
            }
            if totals.moneyIn > 0 {
                let moneyIn = Double(totals.moneyIn)
                Bar(
                    fraction: Double(totals.spending) / moneyIn,
                    pending: Double(totals.investments) / moneyIn,
                    color: EntryKind.spend.color,
                    pendingColor: EntryKind.investment.color
                )
                .help("Fixed costs and investments, out of the money that comes in every month")
                .accessibilityHidden(true)
            }
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    /// "Money in $4,286.67 · Invested $400.00 · Left $2,164.68"
    private var breakdown: Text {
        let separator = Text("  ·  ").foregroundStyle(.tertiary)
        var parts: [Text] = []
        if totals.moneyIn > 0 { parts.append(Text("Money in \(amount(totals.moneyIn))")) }
        if totals.investments > 0 { parts.append(Text("Invested \(amount(totals.investments))")) }
        if totals.moneyIn > 0 { parts.append(Text("Left \(amount(totals.net))")) }
        return parts.dropFirst().reduce(parts[0]) { Text("\($0)\(separator)\($1)") }
    }

    private func amount(_ cents: Int) -> Text {
        Text(Money.format(cents)).fontWeight(.semibold).foregroundStyle(cents < 0 ? Theme.unpaidText : Color.primary)
    }
}

/// One repeat: icon, name, how often and when it's next, and its amount. Click to change it from
/// the next one on.
private struct RepeatRowView: View {
    let item: RepeatSummary
    let ledger: Ledger

    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context

    var body: some View {
        let actions = EntryActions(context: context, app: app, ledger: ledger)
        let entry = item.next.entry
        HStack(spacing: 12) {
            KindIcon(kind: item.kind, category: item.category)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .fontWeight(.medium)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 1) {
                AmountText(cents: item.signedCents)
                if item.frequency != .monthly {
                    Text("\(Money.format(item.monthlyCents)) a month")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            .frame(minWidth: Theme.rowAmountWidth, alignment: .trailing)
        }
        .selectableRow(entry) { actions.editRepeat(entry) }
        .contextMenu { actions.repeatMenu(for: entry) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { actions.editRepeat(entry) }
    }

    /// "Monthly · Next: Fri, Jan 1", or "Monthly until Jun 1 · Next: Fri, Jan 1".
    private var detail: String {
        var text = item.frequency.title
        if let end = item.endDate {
            text += " until \(DayText.short(end, today: ledger.today, calendar: ledger.calendar))"
        }
        return text + " · Next: \(DayText.relative(item.next.sortDate, today: ledger.today, calendar: ledger.calendar))"
    }
}
