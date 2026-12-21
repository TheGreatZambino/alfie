import SwiftUI
import SwiftData

struct DashboardView: View {
    @Query private var incomes: [Income]
    @Query private var bills: [Bill]
    @Query private var transactions: [Transaction]
    @Query private var savingsAccounts: [SavingsAccount]
    @Query private var retirementAccounts: [RetirementAccount]

    @StateObject private var viewModel = DashboardViewModel()
    @State private var showAddTransaction = false
    @State private var showSettings = false
    @State private var settingsDestination: SettingsDestination?

    private var income: Income? { incomes.first }

    private var retirementCommitted: Double {
        income.map { RetirementAccount.committedPerPaycheck(retirementAccounts, cadence: $0.cadence) } ?? 0
    }

    private var periodTransactions: [Transaction] {
        guard let period = viewModel.currentPeriod else { return [] }
        return transactions
            .filter { $0.date >= period.start && $0.date <= period.end }
            .sorted { $0.date > $1.date }
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottomTrailing) {
                ScrollView {
                    VStack(spacing: 14) {
                        header

                        BalanceCard(viewModel: viewModel) {
                            openSavingsSettings()
                        }

                        if !savingsAccounts.isEmpty || !retirementAccounts.isEmpty {
                            HStack(spacing: 12) {
                                ForEach(savingsAccounts) { account in
                                    SavingsTile(name: account.name, balance: account.balance) {
                                        openSavingsSettings()
                                    }
                                }
                                if !retirementAccounts.isEmpty {
                                    SavingsTile(name: "Investments", balance: retirementAccounts.reduce(0) { $0 + $1.balance }) {
                                        openSavingsSettings()
                                    }
                                }
                            }
                        }

                        BillsThisPeriodCard(bills: viewModel.billsDueThisPeriod, period: viewModel.currentPeriod) {
                            openBillsSettings()
                        }

                        RecentTransactionsCard(transactions: periodTransactions)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 90)
                }

                Button {
                    showAddTransaction = true
                } label: {
                    Circle()
                        .fill(Color.moneyFill)
                        .frame(width: 60, height: 60)
                        .overlay(
                            Image(systemName: "plus")
                                .font(.system(size: 24, weight: .semibold))
                                .foregroundStyle(.white)
                        )
                        .shadow(color: Color.moneyFill.opacity(0.32), radius: 10, y: 8)
                }
                .padding(.trailing, 20)
                .padding(.bottom, 16)
            }
            .background(Color.paper)
            .toolbar(.hidden, for: .navigationBar)
            .tint(.money)
            .sheet(isPresented: $showAddTransaction) {
                AddTransactionView(remaining: viewModel.remaining)
            }
            .sheet(isPresented: $showSettings, onDismiss: {
                settingsDestination = nil
            }) {
                SettingsView(initialDestination: settingsDestination)
            }
            .refreshable {
                refresh()
            }
            .onAppear { refresh() }
            .onChange(of: bills) { _, _ in refresh() }
            .onChange(of: transactions) { _, _ in refresh() }
            .onChange(of: incomes) { _, _ in refresh() }
            .onChange(of: savingsAccounts) { _, _ in refresh() }
            .onChange(of: retirementCommitted) { _, _ in refresh() }
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text("FINANCES")
                    .eyebrowStyle(color: .money)
                Text(viewModel.daysUntilNextPay <= 1 ? "Payday is tomorrow" : "Payday in \(viewModel.daysUntilNextPay) days")
                    .font(.screenHeadline)
                    .foregroundStyle(Color.ink)
                    .lineLimit(1)
            }

            Spacer()

            HStack(spacing: 10) {
                NavigationLink {
                    ShoppingListView()
                } label: {
                    circleButton(systemName: "cart")
                }
                NavigationLink {
                    TrendsView()
                } label: {
                    circleButton(systemName: "chart.bar.xaxis")
                }
                Button {
                    showSettings = true
                } label: {
                    circleButton(systemName: "gearshape")
                }
            }
        }
        .frame(minHeight: 84)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    private func circleButton(systemName: String) -> some View {
        Circle()
            .fill(Color.card)
            .overlay(Circle().strokeBorder(Color.cardBorder, lineWidth: 1))
            .overlay(
                Image(systemName: systemName)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Color.inkSecondary)
            )
            .frame(width: 36, height: 36)
            .tapTarget(layoutWidth: 36, layoutHeight: 36)
    }

    private func openSavingsSettings() {
        settingsDestination = .savings
        showSettings = true
    }

    private func openBillsSettings() {
        settingsDestination = .bills
        showSettings = true
    }

    private func refresh() {
        viewModel.refresh(income: income, bills: bills, transactions: transactions, savingsAccounts: savingsAccounts, retirementAccounts: retirementAccounts)
    }
}

// MARK: - Card 1: Balance

private struct BalanceCard: View {
    @ObservedObject var viewModel: DashboardViewModel
    let onTapSavingsOrInvestments: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("LEFT THIS PAY PERIOD")
                .textCase(.uppercase)
                .font(.system(size: 13, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(.white.opacity(0.72))

            Text(viewModel.remaining, format: .currency(code: "USD"))
                .font(.heroNumeralScreen)
                .foregroundStyle(viewModel.remaining < 0 ? negativeColor : .white)

            SegmentedBar(
                segments: [
                    .init(fraction: committedFraction, color: Color(hex: "#F2C94C")),
                    .init(fraction: spentFraction, color: .white),
                ],
                trackColor: .white.opacity(0.22),
                gap: 0
            )

            HStack(spacing: 14) {
                legendItem(color: Color(hex: "#F2C94C"), label: "Committed", action: onTapSavingsOrInvestments)
                legendItem(color: .white, label: "Spent")
                legendItem(color: .white.opacity(0.22), label: "Left")
            }

            Group {
                if viewModel.remaining < 0 {
                    Text("\(viewModel.incomeForPeriod, format: .currency(code: "USD").precision(.fractionLength(0))) in · \(viewModel.billAllocationPerPaycheck + viewModel.totalSpending, format: .currency(code: "USD").precision(.fractionLength(0))) committed")
                } else {
                    Text("\(viewModel.incomeForPeriod, format: .currency(code: "USD").precision(.fractionLength(0))) in · \(viewModel.billAllocationPerPaycheck + viewModel.totalSpending, format: .currency(code: "USD").precision(.fractionLength(0))) committed · \(perDayToPayday, format: .currency(code: "USD").precision(.fractionLength(0)))/day to payday")
                }
            }
            .font(.system(size: 14))
            .foregroundStyle(.white.opacity(0.85))
        }
        .heroCardStyle(pillar: .moneyFill)
    }

    private func legendItem(color: Color, label: String, action: (() -> Void)? = nil) -> some View {
        let content = HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.75))
        }

        return Group {
            if let action {
                Button(action: action) { content }
                    .buttonStyle(.plain)
            } else {
                content
            }
        }
    }

    private let negativeColor = Color(hex: "#FF6B6B")

    private var total: Double { max(viewModel.incomeForPeriod, 1) }
    private var committedFraction: Double { viewModel.billAllocationPerPaycheck / total }
    private var spentFraction: Double { viewModel.totalSpending / total }

    private var perDayToPayday: Double {
        viewModel.daysUntilNextPay > 0 ? viewModel.remaining / Double(viewModel.daysUntilNextPay) : viewModel.remaining
    }
}

// MARK: - Card 2: Savings/Investments tiles

private struct SavingsTile: View {
    let name: String
    let balance: Double
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Text(name)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.inkTertiary)
                Text(balance, format: .currency(code: "USD"))
                    .font(.cardNumeral)
                    .foregroundStyle(Color.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardStyle(radius: 22)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Card 3: Bills this period

private struct BillsThisPeriodCard: View {
    let bills: [Bill]
    let period: PayPeriod?
    let onTap: () -> Void

    private var unpaidCount: Int { bills.filter { !isPast($0) }.count }
    private var unpaidTotal: Double { bills.filter { !isPast($0) }.reduce(0) { $0 + $1.amount } }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("BILLS THIS PAY PERIOD")
                    .sectionLabelStyle()
                Spacer()
                if !bills.isEmpty {
                    Text("\(unpaidCount) left · \(unpaidTotal, format: .currency(code: "USD").precision(.fractionLength(0)))")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.inkSecondary)
                }
            }
            .padding(.bottom, 8)

            if bills.isEmpty {
                HStack(spacing: 12) {
                    IconBadge(systemName: "checkmark.seal.fill", color: .inkTertiary, size: 32)
                    Text("No bills due this period.")
                        .font(.subheadline)
                        .foregroundStyle(Color.inkTertiary)
                }
                .padding(.vertical, 4)
            } else {
                VStack(spacing: 12) {
                    ForEach(Array(bills.enumerated()), id: \.element.id) { index, bill in
                        billRow(bill)
                        if index < bills.count - 1 {
                            Divider().overlay(Color.hairline).padding(.leading, 46)
                        }
                    }
                }
            }
        }
        .cardStyle()
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens Bills")
    }

    private func billRow(_ bill: Bill) -> some View {
        let paid = isPast(bill)
        return HStack(spacing: 12) {
            IconBadge(
                systemName: bill.category?.icon ?? "doc.text.fill",
                color: paid ? .inkTertiary : .money,
                size: 34,
                shape: .roundedSquare(radius: 12)
            )

            VStack(alignment: .leading, spacing: 2) {
                Text(bill.name)
                    .font(.rowTitle)
                    .foregroundStyle(paid ? Color.inkTertiary : Color.ink)
                    .strikethrough(paid)
                Text(paid ? "Paid \(dueDateText(for: bill))" : dueInText(for: bill))
                    .font(.rowDetail)
                    .foregroundStyle(Color.inkTertiary)
            }

            Spacer()

            Text(bill.amount, format: .currency(code: "USD"))
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(paid ? Color.inkQuaternary : Color.ink)
        }
    }

    private func dueDate(for bill: Bill) -> Date {
        guard let period else { return Date() }
        if bill.frequency == .annual { return bill.annualDueDate(in: period) ?? period.start }
        let cal = Calendar.current
        for anchor in [period.start, period.end] {
            var comps = cal.dateComponents([.year, .month], from: anchor)
            comps.day = bill.dueDay
            if let date = cal.date(from: comps), date >= period.start && date <= period.end {
                return date
            }
        }
        var comps = cal.dateComponents([.year, .month], from: period.start)
        comps.day = bill.dueDay
        return cal.date(from: comps) ?? period.start
    }

    private func dueDateText(for bill: Bill) -> String {
        dueDate(for: bill).formatted(.dateTime.month(.abbreviated).day())
    }

    private func dueInText(for bill: Bill) -> String {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: dueDate(for: bill)).day ?? 0
        if days <= 0 { return "Due today" }
        if days == 1 { return "Due tomorrow" }
        return "Due in \(days) days"
    }

    private func isPast(_ bill: Bill) -> Bool {
        dueDate(for: bill) < Calendar.current.startOfDay(for: Date())
    }
}

// MARK: - Card 4: Recent transactions

private struct RecentTransactionsCard: View {
    let transactions: [Transaction]
    @State private var editingTransaction: Transaction?

    private static let previewCount = 5

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("RECENT TRANSACTIONS")
                    .sectionLabelStyle()
                Spacer()
                NavigationLink {
                    TransactionListView()
                } label: {
                    Text("See all")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.money)
                }
            }
            .padding(.bottom, 8)

            if transactions.isEmpty {
                HStack(spacing: 12) {
                    IconBadge(systemName: "list.bullet", color: .inkTertiary, size: 32)
                    Text("No transactions this pay period.")
                        .font(.subheadline)
                        .foregroundStyle(Color.inkTertiary)
                }
                .padding(.vertical, 4)
            } else {
                let visible = Array(transactions.prefix(Self.previewCount))
                VStack(spacing: 8) {
                    ForEach(Array(visible.enumerated()), id: \.element.persistentModelID) { index, transaction in
                        VStack(alignment: .leading, spacing: 2) {
                            TransactionRowView(transaction: transaction)
                            Text(transaction.date, format: .dateTime.month(.abbreviated).day())
                                .font(.rowDetail)
                                .foregroundStyle(Color.inkTertiary)
                                .padding(.leading, 52)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { editingTransaction = transaction }
                        if index < visible.count - 1 {
                            Divider().overlay(Color.hairline).padding(.leading, 52)
                        }
                    }
                }
            }
        }
        .cardStyle()
        .sheet(item: $editingTransaction) { transaction in
            AddTransactionView(editingTransaction: transaction)
        }
    }
}
