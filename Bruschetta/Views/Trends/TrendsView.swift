import SwiftUI
import SwiftData
import Charts

struct TrendsView: View {
    @Query private var incomes: [Income]
    @Query(sort: \Transaction.date, order: .reverse) private var transactions: [Transaction]

    @State private var mode: TrendsMode = .payPeriod
    @State private var rangeFilter: TrendsRangeFilter = .allTime
    @State private var showAddTransaction = false

    private var income: Income? { incomes.first }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Picker("View", selection: $mode) {
                    ForEach(TrendsMode.allCases) { m in
                        Text(m.label).tag(m)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                if let income {
                    let periods = buildPeriods(income: income)
                    let data = buildData(periods: periods)

                    SpendingTrendChart(data: data, mode: mode, rangeFilter: $rangeFilter)
                        .padding(.horizontal)

                    // With a range selected, keep the card so it can show its empty state.
                    if !categoryTotals.isEmpty || rangeFilter != .allTime {
                        SpendingByCategoryCard(items: categoryTotals)
                            .padding(.horizontal)
                    }

                    Divider()

                    ForEach(data.reversed()) { bucket in
                        PeriodBucketRow(bucket: bucket, mode: mode)
                    }
                    .padding(.horizontal)
                } else {
                    ContentUnavailableView(
                        "No Income Set",
                        systemImage: "chart.bar",
                        description: Text("Set up your income in Settings to see spending trends.")
                    )
                }
            }
            .padding(.vertical)
        }
        .navigationTitle("Trends")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAddTransaction = true } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(isPresented: $showAddTransaction) {
            AddTransactionView()
        }
    }

    private func buildPeriods(income: Income) -> [PayPeriod] {
        let all: [PayPeriod]
        switch mode {
        case .payPeriod:
            let current = PayPeriodCalculator.currentPayPeriod(nextPayDate: income.nextPayDate, cadence: income.cadence)
            // Generate enough history to cover all transactions, capped at 24 periods
            let past = PayPeriodCalculator.previousPayPeriods(nextPayDate: income.nextPayDate, cadence: income.cadence, count: 24)
            all = past + [current]
        case .monthly:
            all = PayPeriodCalculator.calendarMonths(count: 24)
        }

        if let range = rangeFilter.dateInterval {
            return all.filter { $0.end >= range.start && $0.start <= range.end }
        }
        return filterToRelevant(all)
    }

    /// Keeps only periods that contain at least one transaction, plus the current period
    /// and one period before the earliest transaction (so there's always context).
    /// If there are no transactions at all, returns just the previous period + current.
    private func filterToRelevant(_ periods: [PayPeriod]) -> [PayPeriod] {
        guard !periods.isEmpty else { return periods }
        let current = periods.last!

        let txnDates = transactions.map(\.date)
        guard let earliest = txnDates.min() else {
            // No transactions — show one prior period + current
            let prior = periods.dropLast().last
            return [prior, current].compactMap { $0 }
        }

        // Find the first period that contains or precedes the earliest transaction
        let firstRelevantIndex = periods.firstIndex(where: { $0.end >= earliest }) ?? 0
        // Include one period before that for context, if available
        let startIndex = max(0, firstRelevantIndex - 1)
        return Array(periods[startIndex...])
    }

    /// Aggregate spending by category for transactions within the selected date range, keyed by
    /// the real `Category` object (matching `DashboardViewModel.spendingByCategory`'s pattern)
    /// so it can feed `SpendingByCategoryCard` directly.
    private var categoryTotals: [(category: Category, amount: Double)] {
        let range = rangeFilter.dateInterval
        var grouped: [ObjectIdentifier: (category: Category, amount: Double)] = [:]
        for t in transactions where !t.isIncome {
            // The interval's end is the first instant of the next range, so it's excluded.
            if let range, t.date < range.start || t.date >= range.end { continue }
            guard let category = t.category else { continue }
            let key = ObjectIdentifier(category)
            grouped[key, default: (category, 0)].amount += t.amount
        }
        return grouped.values.sorted { $0.amount > $1.amount }
    }

    private func buildData(periods: [PayPeriod]) -> [SpendingBucket] {
        periods.map { period in
            let periodTxns = transactions.filter { !$0.isIncome && $0.date >= period.start && $0.date <= period.end }
            let total = periodTxns.reduce(0) { $0 + $1.amount }

            var byCategory: [String: Double] = [:]
            for t in periodTxns {
                let name = t.category?.name ?? "Uncategorized"
                byCategory[name, default: 0] += t.amount
            }
            let breakdown = byCategory
                .map { CategorySlice(name: $0.key, amount: $0.value) }
                .sorted { $0.amount > $1.amount }

            return SpendingBucket(period: period, total: total, breakdown: breakdown)
        }
    }
}

// MARK: - Supporting types

enum TrendsMode: String, CaseIterable, Identifiable {
    case payPeriod, monthly
    var id: Self { self }
    var label: String {
        switch self {
        case .payPeriod: return "Pay Periods"
        case .monthly:   return "Monthly"
        }
    }
}

enum TrendsRangeFilter: String, CaseIterable, Identifiable {
    case allTime, thisWeek, lastWeek, thisMonth, lastMonth, thisQuarter, lastQuarter, thisYear

    var id: Self { self }

    var label: String {
        switch self {
        case .allTime:      return "All Time"
        case .thisWeek:     return "This Week"
        case .lastWeek:     return "Last Week"
        case .thisMonth:    return "This Month"
        case .lastMonth:    return "Last Month"
        case .thisQuarter:  return "This Quarter"
        case .lastQuarter:  return "Last Quarter"
        case .thisYear:     return "This Year"
        }
    }

    /// The calendar range this filter represents, or `nil` for "All Time" (no filtering).
    var dateInterval: DateInterval? {
        let calendar = Calendar.current
        let now = Date()
        switch self {
        case .allTime:
            return nil
        case .thisWeek:
            return calendar.dateInterval(of: .weekOfYear, for: now)
        case .lastWeek:
            guard let date = calendar.date(byAdding: .weekOfYear, value: -1, to: now) else { return nil }
            return calendar.dateInterval(of: .weekOfYear, for: date)
        case .thisMonth:
            return calendar.dateInterval(of: .month, for: now)
        case .lastMonth:
            guard let date = calendar.date(byAdding: .month, value: -1, to: now) else { return nil }
            return calendar.dateInterval(of: .month, for: date)
        case .thisQuarter:
            return Self.quarterInterval(containing: now, calendar: calendar)
        case .lastQuarter:
            guard let date = calendar.date(byAdding: .month, value: -3, to: now) else { return nil }
            return Self.quarterInterval(containing: date, calendar: calendar)
        case .thisYear:
            return calendar.dateInterval(of: .year, for: now)
        }
    }

    private static func quarterInterval(containing date: Date, calendar: Calendar) -> DateInterval {
        let components = calendar.dateComponents([.year, .month], from: date)
        guard let year = components.year, let month = components.month else {
            return DateInterval(start: date, end: date)
        }
        let quarterStartMonth = ((month - 1) / 3) * 3 + 1
        let start = calendar.date(from: DateComponents(year: year, month: quarterStartMonth, day: 1)) ?? date
        let end = calendar.date(byAdding: .month, value: 3, to: start) ?? date
        return DateInterval(start: start, end: end)
    }
}

struct SpendingBucket: Identifiable {
    let id = UUID()
    let period: PayPeriod
    let total: Double
    let breakdown: [CategorySlice]
}

struct CategorySlice: Identifiable {
    let id = UUID()
    let name: String
    let amount: Double
}

// MARK: - Chart

private struct SpendingTrendChart: View {
    let data: [SpendingBucket]
    let mode: TrendsMode
    @Binding var rangeFilter: TrendsRangeFilter

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Spending Over Time", systemImage: "chart.bar.fill")
                    .font(.headline)

                Spacer()

                Menu {
                    ForEach(TrendsRangeFilter.allCases) { filter in
                        Button {
                            rangeFilter = filter
                        } label: {
                            if filter == rangeFilter {
                                Label(filter.label, systemImage: "checkmark")
                            } else {
                                Text(filter.label)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(rangeFilter.label)
                        Image(systemName: "chevron.down")
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.money)
                }
            }

            Chart(data) { bucket in
                BarMark(
                    x: .value("Period", shortLabel(for: bucket.period, mode: mode)),
                    y: .value("Spent", bucket.total)
                )
                .foregroundStyle(Color.money)
                .cornerRadius(4)
            }
            .chartYAxis {
                AxisMarks(format: .currency(code: "USD"))
            }
            .frame(height: 180)
        }
        .cardStyle()
    }

    private func shortLabel(for period: PayPeriod, mode: TrendsMode) -> String {
        switch mode {
        case .payPeriod:
            let fmt = Date.FormatStyle().month(.twoDigits).day(.twoDigits)
            return period.start.formatted(fmt)
        case .monthly:
            return period.start.formatted(.dateTime.month(.abbreviated))
        }
    }
}

// MARK: - Period row

private struct PeriodBucketRow: View {
    let bucket: SpendingBucket
    let mode: TrendsMode

    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(rangeLabel)
                            .font(.subheadline.bold())
                            .foregroundStyle(.primary)
                        Text(periodSubtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(bucket.total, format: .currency(code: "USD"))
                        .font(.subheadline.bold())
                        .foregroundStyle(Color.money)
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(18)
            }
            .buttonStyle(.plain)

            if expanded && !bucket.breakdown.isEmpty {
                Divider()
                    .padding(.horizontal)

                VStack(spacing: 0) {
                    ForEach(bucket.breakdown) { slice in
                        HStack {
                            Text(slice.name)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(slice.amount, format: .currency(code: "USD"))
                                .font(.subheadline)
                        }
                        .padding(.horizontal)
                        .padding(.vertical, 8)

                        if slice.id != bucket.breakdown.last?.id {
                            Divider().padding(.horizontal)
                        }
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if expanded && bucket.breakdown.isEmpty {
                Text("No spending recorded.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding()
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.06), radius: 8, y: 3)
    }

    private var rangeLabel: String {
        let fmt = Date.FormatStyle().month(.twoDigits).day(.twoDigits)
        if mode == .monthly {
            return bucket.period.start.formatted(.dateTime.month(.wide).year())
        }
        return "\(bucket.period.start.formatted(fmt)) – \(bucket.period.end.formatted(fmt))"
    }

    private var periodSubtitle: String {
        if mode == .monthly {
            let fmt = Date.FormatStyle().month(.twoDigits).day(.twoDigits)
            return "\(bucket.period.start.formatted(fmt)) – \(bucket.period.end.formatted(fmt))"
        }
        return "\(bucket.breakdown.count) categor\(bucket.breakdown.count == 1 ? "y" : "ies")"
    }
}
