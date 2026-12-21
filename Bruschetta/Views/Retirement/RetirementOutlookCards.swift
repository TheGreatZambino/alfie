import SwiftUI
import Charts

private let currencyWhole = FloatingPointFormatStyle<Double>.Currency(code: "USD").precision(.fractionLength(0))

/// "Are you on track?" card: whether the projected savings can fund the income goal through
/// as long as possible, and how long it lasts.
struct OnTrackCard: View {
    let report: RetirementReport
    let plan: RetirementPlan

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("ARE YOU ON TRACK?").sectionLabelStyle()
                Spacer()
                NavigationLink { RetirementSourcesView() } label: {
                    Image(systemName: "info.circle").foregroundStyle(Color.inkTertiary)
                }
            }

            HStack(spacing: 16) {
                ZStack {
                    Circle().stroke(Color.retirementTint, lineWidth: 10)
                    Circle()
                        .trim(from: 0, to: report.expected.fundedFraction)
                        .stroke(color, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text(RetirementReport.lastsLabel(report.expected))
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.ink)
                        Text("lasts to")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Color.inkTertiary)
                    }
                }
                .frame(width: 76, height: 76)

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 19, weight: .bold))
                        .foregroundStyle(color)
                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.inkSecondary)
                }
            }

            VStack(spacing: 8) {
                row("Projected at retirement", report.accumulation.expected)
                if let needed = report.neededAtRetirement {
                    row("Savings needed", needed)
                    if needed > report.accumulation.expected {
                        row("Gap", needed - report.accumulation.expected, emphasize: true)
                    }
                }
            }

            scenarioLine
            scenarioCaption

            if let extra = report.extraMonthlyNeeded, extra > 0.5 {
                Label("Saving about \(extra.formatted(currencyWhole)) more per month would close the gap.", systemImage: "arrow.up.right.circle")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.ink)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.retirementTint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            Text("Estimate in today's dollars. Your goal is treated as spending money after taxes. Includes Social Security and federal tax with simplifications; see Sources.")
                .font(.rowDetail)
                .foregroundStyle(Color.inkTertiary)

            NavigationLink {
                RetirementAssumptionsView(plan: plan)
            } label: {
                HStack {
                    Text("Assumptions")
                    Spacer()
                    Text(summary)
                        .foregroundStyle(Color.inkTertiary)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.inkQuaternary)
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.retirement)
            }
        }
        .cardStyle()
    }

    private var summary: String {
        String(format: "%.1f%% stocks / %.1f%% bonds", plan.stockRealReturnPercent, plan.bondRealReturnPercent)
    }

    private var title: String {
        switch report.status {
        case .onTrack: return "On track"
        case .close: return "Almost there"
        case .behind: return "Room to grow"
        }
    }

    private var color: Color {
        switch report.status {
        case .onTrack: return .money
        case .close: return .food
        case .behind: return .training
        }
    }

    private var subtitle: String {
        if let age = report.expected.firstShortfallAge {
            return "At this pace your income goal is covered until about age \(age). Saving a bit more or retiring a little later stretches it further."
        }
        return "Your income goal is covered to age \(RetirementProjector.horizonAge) and beyond."
    }

    private var scenarioLine: some View {
        HStack(spacing: 10) {
            scenario("Weak markets", report.low)
            scenario("Expected", report.expected)
            scenario("Strong markets", report.high)
        }
        .padding(.bottom, 2)
    }

    private var scenarioCaption: some View {
        Text("The same plan run three ways: returns 2 points lower, as assumed, and 2 points higher each year. Each shows how long your income goal lasts. It's a stress test, not a forecast.")
            .font(.rowDetail)
            .foregroundStyle(Color.inkTertiary)
    }

    private func scenario(_ label: String, _ result: DrawdownResult) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.rowDetail).foregroundStyle(Color.inkTertiary).lineLimit(1).minimumScaleFactor(0.8)
            Text("Lasts to \(RetirementReport.lastsLabel(result))")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(result.isFullyFunded ? Color.money : Color.food)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.retirementTint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func row(_ label: String, _ value: Double, emphasize: Bool = false) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 14))
                .foregroundStyle(Color.inkSecondary)
            Spacer()
            Text(value, format: .currency(code: "USD").precision(.fractionLength(0)))
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(emphasize ? Color.training : Color.ink)
        }
    }
}

/// Household savings from now until retirement, with a low/high range and the savings needed.
struct ProjectionChartCard: View {
    let report: RetirementReport

    private struct Band: Identifiable {
        let years: Double
        let low: Double
        let high: Double
        var id: Double { years }
    }

    private var outlook: RetirementOutlook { report.accumulation }

    private var bands: [Band] {
        zip(outlook.lowSeries, outlook.highSeries).map { Band(years: $0.years, low: $0.balance, high: $1.balance) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("SAVINGS UNTIL RETIREMENT").sectionLabelStyle()
                Spacer()
                Text("Today's dollars")
                    .font(.rowDetail)
                    .foregroundStyle(Color.inkTertiary)
            }

            if outlook.totalMonths > 0 {
                Chart {
                    ForEach(bands) { band in
                        AreaMark(
                            x: .value("Years", band.years),
                            yStart: .value("Low", band.low),
                            yEnd: .value("High", band.high)
                        )
                        .foregroundStyle(Color.retirement.opacity(0.18))
                    }
                    ForEach(outlook.expectedSeries) { point in
                        LineMark(x: .value("Years", point.years), y: .value("Savings", point.balance))
                            .foregroundStyle(Color.retirement)
                            .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                            .interpolationMethod(.monotone)
                    }
                    if let needed = report.neededAtRetirement, needed > 0 {
                        RuleMark(y: .value("Needed", needed))
                            .foregroundStyle(Color.training)
                            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                            .annotation(position: .top, alignment: .leading) {
                                Text("Needed")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(Color.training)
                            }
                    }
                }
                .chartXAxis {
                    AxisMarks { value in
                        AxisGridLine().foregroundStyle(Color.hairline)
                        AxisValueLabel {
                            if let years = value.as(Double.self) { Text("\(Int(years))y") }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks { value in
                        AxisGridLine().foregroundStyle(Color.hairline)
                        AxisValueLabel {
                            if let amount = value.as(Double.self) {
                                Text(amount, format: .currency(code: "USD").notation(.compactName).precision(.fractionLength(0...1)))
                            }
                        }
                    }
                }
                .frame(height: 200)

                HStack(spacing: 14) {
                    legend(color: .retirement, text: "Expected")
                    legend(color: .retirement.opacity(0.3), text: "Weak–strong markets range")
                }
                Text("The shaded range shows savings if every return came in 2 percentage points lower or higher than assumed. It's a stress test, not a forecast.")
                    .font(.rowDetail)
                    .foregroundStyle(Color.inkTertiary)
            } else {
                Text("You've reached your retirement age, so there's no time left to project.")
                    .font(.system(size: 14))
                    .foregroundStyle(Color.inkSecondary)
            }
        }
        .cardStyle()
    }

    private func legend(color: Color, text: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 14, height: 6)
            Text(text).font(.rowDetail).foregroundStyle(Color.inkSecondary)
        }
    }
}

/// Where retirement income comes from each year, and what taxes take out.
struct RetirementIncomeCard: View {
    let report: RetirementReport

    private struct Phase: Identifiable {
        let years: [DrawdownYear]
        var id: Int { years.first?.age ?? 0 }
        var first: DrawdownYear { years[0] }
        var title: String {
            let a = years.first!.age, b = years.last!.age
            let range = a == b ? "Age \(a)" : "Ages \(a)–\(b)"
            return range
        }
    }

    /// Consecutive years grouped by how much Social Security is coming in, so a delayed claim
    /// shows as its own phase.
    private var phases: [Phase] {
        var groups: [[DrawdownYear]] = []
        for year in report.expected.years {
            if let last = groups.last?.last, abs(last.socialSecurity - year.socialSecurity) < 1 {
                groups[groups.count - 1].append(year)
            } else {
                groups.append([year])
            }
        }
        return groups.map { Phase(years: $0) }
    }

    private func phaseBlock(_ phase: Phase) -> some View {
        let year = phase.first
        let accounts = year.taxableWithdrawal + year.preTaxWithdrawal + year.rothWithdrawal
        return VStack(spacing: 8) {
            HStack {
                Text(phase.title).font(.system(size: 13, weight: .bold)).foregroundStyle(Color.retirement)
                Spacer()
                Text(year.socialSecurity > 0 ? "Social Security started" : "Before Social Security")
                    .font(.rowDetail).foregroundStyle(Color.inkTertiary)
            }
            line("Social Security", year.socialSecurity)
            line("From your accounts", accounts)
            line("Taxes", -year.totalTaxes)
            Divider().overlay(Color.hairline)
            line("Spendable per year", year.netIncome, bold: true)
        }
        .padding(12)
        .background(Color.retirementTint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("RETIREMENT INCOME").sectionLabelStyle()
                Spacer()
                NavigationLink { RetirementSourcesView() } label: {
                    Image(systemName: "info.circle").foregroundStyle(Color.inkTertiary)
                }
            }

            if !phases.isEmpty {
                VStack(spacing: 14) {
                    ForEach(phases) { phase in phaseBlock(phase) }
                }
                Text("Spendable income is after taxes. Years before Social Security starts are paid entirely from your accounts, so withdrawals are higher then.")
                    .font(.rowDetail)
                    .foregroundStyle(Color.inkTertiary)
            }
        }
        .cardStyle()
    }

    private func line(_ label: String, _ value: Double, bold: Bool = false) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 14, weight: bold ? .semibold : .regular))
                .foregroundStyle(Color.inkSecondary)
            Spacer()
            Text(value, format: .currency(code: "USD").precision(.fractionLength(0)))
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.ink)
        }
    }
}
