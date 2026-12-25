//
//  OverviewView.swift
//  Mint
//
//  Created by Andy Joe on 10/2/26.
//

import SwiftData
import SwiftUI

/// The home screen: how much you have, where it's heading, and what's coming up.
struct OverviewView: View {
    let entries: [LedgerEntry]
    let ledger: Ledger

    @Environment(AppModel.self) private var app
    @AppStorage(SettingsKey.lowBalanceLimit) private var lowBalanceLimit = ReminderSettings.standard.limitCents
    @State private var selection = RowSelection()
    /// Coming up and This month side by side, or stacked when there isn't room.
    @State private var isWide = true

    /// Days the chart shows before and after today.
    private static let chartDaysBack = 30
    private static let chartDaysAhead = 90
    /// Coming up goes beside This month only when it gets at least this much room.
    private static let comingUpMinWidth: CGFloat = 420
    private static let thisMonthWidth: CGFloat = 340
    private static let columnSpacing: CGFloat = 20

    var body: some View {
        let today = ledger.today
        let balance = ledger.currentBalance(entries)
        let points = ledger.dailyBalances(
            entries,
            from: ledger.addingDays(-Self.chartDaysBack, to: today),
            through: ledger.addingDays(Self.chartDaysAhead, to: today)
        )
        let comingUpEnd = ledger.addingDays(Ledger.comingUpDays, to: today)
        let inFourWeeks = points.last { $0.isProjected && $0.day <= comingUpEnd }?.cents ?? balance
        let lowest = ledger.lowestBalance(in: points) ?? BalancePoint(day: today, cents: balance, isProjected: false)
        let isLow = lowest.cents < lowBalanceLimit
        let forecast = ledger.forecast(entries)
        // Overdue entries get their own section. Everything else expected in the next four weeks,
        // scheduled or just due, goes in Coming up with the balance after it.
        let overdue = forecast.map(\.item).filter(ledger.isOverdue)
        let comingUp = forecast.filter { !ledger.isOverdue($0.item) && $0.day <= comingUpEnd }

        Page {
            VStack(spacing: 20) {
                BalancePanel(
                    balance: balance,
                    inFourWeeks: inFourWeeks,
                    lowest: lowest,
                    isLow: isLow,
                    limit: lowBalanceLimit,
                    points: points,
                    ledger: ledger
                )

                if isLow {
                    Label {
                        Text(lowBalanceWarning(lowest))
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    }
                    .font(.callout.weight(.medium))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Color.red.opacity(0.1), in: .rect(cornerRadius: 12, style: .continuous))
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                if !overdue.isEmpty {
                    OverdueSection(entries: overdue.map(\.entry), ledger: ledger)
                }

                // One layout or the other, so each section is built once.
                let layout = isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: Self.columnSpacing)) : AnyLayout(VStackLayout(spacing: Self.columnSpacing))
                layout {
                    comingUpSection(comingUp)
                    ThisMonthCard(entries: entries, ledger: ledger)
                        .frame(width: isWide ? Self.thisMonthWidth : nil)
                }
            }
        }
        // Measured on the page, which is as wide as the window, so the page itself never has to
        // be wider than the window for the columns to fit side by side.
        .onGeometryChange(for: Bool.self) {
            Page<EmptyView>.contentWidth(in: $0.size.width) >= Self.comingUpMinWidth + Self.columnSpacing + Self.thisMonthWidth
        } action: { isWide = $0 }
        .keyboardRows((overdue + comingUp.map(\.item)).map(\.entry), selection: selection, ledger: ledger)
    }

    /// "Your balance is projected to drop to $320.00 on Oct 14, 2026, below your $500.00 limit."
    private func lowBalanceWarning(_ lowest: BalancePoint) -> String {
        var text = "Your balance is projected to drop to \(Money.format(lowest.cents)) on \(DayText.full(lowest.day))"
        if lowBalanceLimit != 0 {
            text += ", below your \(Money.format(lowBalanceLimit)) limit"
        }
        return text + "."
    }

    private func comingUpSection(_ steps: [ForecastStep<LedgerEntry>]) -> some View {
        TitledSection("Coming up") {
            Button("See all") { app.selection = .transactions }
                .buttonStyle(.accentLink)
        } content: {
            if steps.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Nothing in the next four weeks.")
                        .foregroundStyle(.secondary)
                    if entries.isEmpty {
                        Text("Add your paycheck and regular bills to see where your balance is heading.")
                        HStack {
                            Button("Add Income") { app.editor = .new(.income) }
                            Button("Add a Bill") { app.editor = .newBill }
                        }
                        .buttonBorderShape(.capsule)
                    }
                }
                .card()
            } else {
                RowCard(items: steps, id: \.item.id) { step in
                    EntryRowView(entry: step.item.entry, ledger: ledger, balanceAfter: step.balanceAfter)
                }
            }
        }
    }
}

/// Unpaid entries past their due date, each with a button to mark it paid or received.
struct OverdueSection: View {
    let entries: [Entry]
    let ledger: Ledger

    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var context

    var body: some View {
        TitledSection("Overdue", tint: Theme.unpaidText) {
            if entries.count > 1 {
                Text(Money.format(entries.reduce(0) { $0 + $1.signedCents }, showPlus: true))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        } content: {
            RowCard(items: entries, id: \.persistentModelID) { entry in
                EntryRowView(entry: entry, ledger: ledger) {
                    Button("Mark \(entry.kind.completedLabel)") {
                        EntryActions(context: context, app: app, ledger: ledger).complete(entry)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                    .help(EntryActions.completeTitle(for: entry.kind))
                }
            }
        }
    }
}

/// The balance, where it's heading in one line, and a chart. Hovering over the chart shows the
/// balance on that day instead.
private struct BalancePanel: View {
    let balance: Int
    let inFourWeeks: Int
    let lowest: BalancePoint
    /// The lowest balance ahead is below the limit set in Settings.
    let isLow: Bool
    /// The low-balance limit set in Settings.
    let limit: Int
    let points: [BalancePoint]
    let ledger: Ledger

    @Environment(AppModel.self) private var app
    /// The day under the pointer in the chart.
    @State private var hovered: BalancePoint?

    var body: some View {
        // Hovering over any day but today shows that day's balance, compared with today's.
        let shown = hovered.flatMap { $0.day == ledger.today ? nil : $0 }
        let cents = shown?.cents ?? balance
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Balance")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    // Matching the bank is the most common correction, so it's here, not only in Settings.
                    Button("Adjust…") { app.adjustingBalance = .main }
                        .buttonStyle(.accentLink)
                        .font(.subheadline)
                        .help("Set your balance to what your bank shows (⇧⌘B)")
                }
                MoneyText(cents: cents, size: 38)
                    .foregroundStyle(cents < 0 ? Theme.unpaidText : Color.primary)
                if let shown {
                    comparison(shown)
                } else {
                    outlook
                }
            }
            // The digits roll to each day's balance as the pointer moves along the chart.
            .animation(Motion.quick, value: shown)

            // Mark the low point only if it's below today's balance.
            BalanceChart(
                points: points,
                ledger: ledger,
                lowest: lowest.cents < balance ? lowest : nil,
                limit: limit,
                selection: $hovered
            )
            .frame(height: 180)
        }
        .card()
    }

    /// "+$825.16 vs. today", for the day under the pointer.
    private func comparison(_ point: BalancePoint) -> some View {
        let change = point.cents - balance
        let amount = Text(Money.format(change, showPlus: true)).fontWeight(.semibold).foregroundStyle(.primary)
        return Group {
            if change == 0 {
                Text("Same as today")
            } else {
                Text("\(amount) vs. today")
            }
        }
        .foregroundStyle(.secondary)
        .font(.callout)
        .monospacedDigit()
        .lineLimit(1)
        .contentTransition(.numericText(value: Double(change)))
    }

    /// "In 4 weeks $12,808.90 (+$3,510.61) · Lowest $9,068.90 (Oct 12)"
    private var outlook: some View {
        let change = inFourWeeks - balance
        let lowestDay = DayText.short(lowest.day, today: ledger.today, calendar: ledger.calendar)
        let ahead = Text(Money.format(inFourWeeks)).fontWeight(.semibold).foregroundStyle(.primary)
        let changeText = Text(change == 0 ? "" : " (\(Money.format(change, showPlus: true)))")
        let separator = Text("  ·  ").foregroundStyle(.tertiary)
        let low = Text(Money.format(lowest.cents)).fontWeight(.semibold).foregroundStyle(isLow ? Theme.unpaidText : Color.primary)
        return Text("In 4 weeks \(ahead)\(changeText)\(separator)Lowest \(low) (\(lowestDay))")
            .foregroundStyle(.secondary)
            .font(.callout)
            .monospacedDigit()
            .lineLimit(1)
            .contentTransition(.numericText())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("In 4 weeks \(Money.format(inFourWeeks)), lowest ahead \(Money.format(lowest.cents)) on \(lowestDay)")
    }
}

/// This month so far, what's still expected before it ends, and the top spending categories.
private struct ThisMonthCard: View {
    let entries: [LedgerEntry]
    let ledger: Ledger

    var body: some View {
        let month = StatsPeriod.month.range(containing: ledger.today, calendar: ledger.calendar)
        let paid = ledger.totals(entries, in: month)
        let pending = ledger.pendingTotals(entries, in: month.map { ledger.today...$0.upperBound })
        let monthEnd = paid.net + pending.net
        let largest = Double(max(paid.moneyIn + pending.moneyIn, paid.moneyOut + pending.moneyOut, 1))
        let categories = Array(ledger.spendingByCategory(entries, in: month).prefix(4))

        TitledSection("This month") {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("By month end")
                            .foregroundStyle(.secondary)
                        Spacer()
                        MoneyText(cents: monthEnd, size: 22, showPlus: true)
                            .foregroundStyle(Theme.signed(monthEnd))
                    }
                    Text("So far \(Money.format(paid.net, showPlus: true))")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .accessibilityElement(children: .combine)

                BarRow(
                    title: "In",
                    detail: flow(paid.moneyIn, pending.moneyIn, "expected"),
                    fraction: Double(paid.moneyIn) / largest,
                    pending: Double(pending.moneyIn) / largest,
                    color: .green
                )
                BarRow(
                    title: "Out",
                    detail: flow(paid.moneyOut, pending.moneyOut, "to go"),
                    fraction: Double(paid.moneyOut) / largest,
                    pending: Double(pending.moneyOut) / largest,
                    color: EntryKind.spend.color
                )

                if !categories.isEmpty {
                    Divider()
                    let top = Double(max(categories[0].cents, 1))
                    VStack(spacing: 10) {
                        ForEach(categories, id: \.name) { category in
                            BarRow(
                                title: category.name,
                                symbol: EntryKind.spend.symbol(forCategory: category.name),
                                detail: Money.format(category.cents),
                                fraction: Double(category.cents) / top,
                                color: EntryKind.spend.color
                            )
                        }
                    }
                }
            }
            .card()
        }
    }

    /// "$1,650.00 · $1,269.39 to go", or just the amount when nothing more is expected.
    private func flow(_ paid: Int, _ pending: Int, _ pendingWords: String) -> String {
        pending == 0 ? Money.format(paid) : "\(Money.format(paid)) · \(Money.format(pending)) \(pendingWords)"
    }
}
