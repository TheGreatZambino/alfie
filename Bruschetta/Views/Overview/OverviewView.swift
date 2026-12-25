import SwiftUI
import SwiftData
import WidgetKit
import MessageUI

struct OverviewView: View {
    @Binding var selectedTab: AppTab
    let trackedModules: Set<TrackedModule>
    @AppStorage(OverviewLayout.storageKey) private var layoutRaw = ""

    @Query(sort: \WorkoutSession.date, order: .reverse) private var sessions: [WorkoutSession]
    @Query private var workoutGoals: [WorkoutGoals]
    @Query private var recoveryEntries: [RecoveryEntry]
    @Query private var incomes: [Income]
    @Query private var bills: [Bill]
    @Query private var savingsAccounts: [SavingsAccount]
    @Query private var retirementAccounts: [RetirementAccount]

    private var retirementCommitted: Double {
        income.map { RetirementAccount.committedPerPaycheck(retirementAccounts, cadence: $0.cadence) } ?? 0
    }
    @Query private var transactions: [Transaction]
    @Query private var nutritionEntries: [NutritionEntry]
    @Query private var nutritionGoals: [NutritionGoals]
    @Query private var weightEntries: [WeightEntry]
    @Query private var waterEntries: [WaterEntry]

    @ObservedObject private var health = HealthKitManager.shared
    @StateObject private var viewModel = OverviewViewModel()
    @State private var showSettings = false
    @State private var showCustomize = false
    @State private var showBreakdown = false
    @State private var showFeedback = false
    @State private var showMailUnavailableAlert = false
    @State private var feedbackResult: Result<MFMailComposeResult, Error>?

    private let feedbackRecipient = "zkrauch@gmail.com"

    private var income: Income? { incomes.first }

    // SwiftData @Model equality is identity-based, so editing an existing Transaction in
    // place (see AddTransactionView.save()) doesn't change `transactions` itself. Watch a
    // snapshot of the mutable fields so edits are picked up without a manual refresh.
    private var transactionsSnapshot: [TransactionSnapshot] {
        transactions.map {
            TransactionSnapshot(
                id: $0.persistentModelID,
                amount: $0.amount,
                isIncome: $0.isIncome,
                date: $0.date,
                categoryID: $0.category?.persistentModelID
            )
        }
    }

    private var weightSignature: [Double] {
        weightEntries.map(\.pounds) + [weightEntries.count > 0 ? 1 : 0, nutritionGoals.first?.goalWeightPounds ?? 0, nutritionGoals.first?.startWeightPounds ?? 0, (nutritionGoals.first?.includeWeightInNutrition ?? true) ? 1 : 0]
    }

    private var caloriesToday: Double {
        let calendar = Calendar.current
        return nutritionEntries
            .filter { calendar.isDateInToday($0.date) }
            .reduce(0) { $0 + $1.calories }
    }

    private var daysToPayday: Int? {
        income.map { PayPeriodCalculator.daysUntilNextPay(nextPayDate: $0.nextPayDate, cadence: $0.cadence) }
    }

    private var scrollContent: some View {
        VStack(spacing: 14) {
            header

            ForEach(OverviewLayout.blocks(OverviewLayout.cards(stored: layoutRaw, modules: trackedModules))) { block in
                switch block {
                case .single:
                    WeekTriadCard(viewModel: viewModel, trackedModules: trackedModules, selectedTab: $selectedTab, showBreakdown: { showBreakdown = true })
                case .rows(let cards):
                    PillarRowsCard(viewModel: viewModel, caloriesToday: caloriesToday, daysToPayday: daysToPayday, cards: cards, selectedTab: $selectedTab)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 14)
    }

    private var screenBody: some View {
        ScrollView {
            scrollContent
        }
        .background(Color.paper)
        .toolbar(.hidden, for: .navigationBar)
        .tint(.ink)
        .sheet(isPresented: $showBreakdown) {
            ScoreBreakdownView(viewModel: viewModel, trackedModules: trackedModules)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .sheet(isPresented: $showCustomize) {
            OverviewEditView(trackedModules: trackedModules)
        }
        .sheet(isPresented: $showFeedback) {
            FeedbackMailView(recipient: feedbackRecipient, result: $feedbackResult)
        }
        .alert("Mail Not Set Up", isPresented: $showMailUnavailableAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Please set up the Mail app on your device, or email me directly at \(feedbackRecipient).")
        }
        .refreshable { refresh() }
        .onAppear { refresh() }
    }

    var body: some View {
        NavigationStack {
            screenBody
                .modifier(RefreshOnChange(sessions: sessions, transactions: transactions, transactionsSnapshot: transactionsSnapshot, nutritionEntries: nutritionEntries, incomes: incomes, bills: bills, savingsAccounts: savingsAccounts, retirementCommitted: retirementCommitted, workoutGoals: workoutGoals, recoveryEntries: recoveryEntries, recoveryGoalSignature: recoveryGoalSignature, nutritionGoals: nutritionGoals, nutritionCalorieGoal: nutritionGoals.first?.calorieGoal, nutritionWaterGoal: nutritionGoals.first?.waterGoalOunces, nutritionWaterTrackingEnabled: nutritionGoals.first?.isWaterTrackingEnabled, weightSignature: weightSignature, healthAuthorized: health.isAuthorized, healthDataVersion: health.dataVersion, refresh: refresh))
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text(dateEyebrowText)
                    .eyebrowStyle()
                HStack(spacing: 8) {
                    Text(verdictText)
                        .font(.screenHeadline)
                        .foregroundStyle(Color.ink)
                        .lineLimit(1)
                    GradeBadge(grade: WeekGrade(score: viewModel.overallScore).foodGrade, size: 24)
                }
            }

            Spacer()

            Button { showCustomize = true } label: {
                Circle()
                    .fill(Color.card)
                    .overlay(Circle().strokeBorder(Color.cardBorder, lineWidth: 1))
                    .overlay(
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Color.inkSecondary)
                    )
                    .frame(width: 36, height: 36)
                    .tapTarget(layoutWidth: 36, layoutHeight: 36)
            }
            .accessibilityLabel("Customize Overview")
            .padding(.trailing, 8)

            Button { presentFeedback() } label: {
                Circle()
                    .fill(Color.card)
                    .overlay(Circle().strokeBorder(Color.cardBorder, lineWidth: 1))
                    .overlay(
                        Image(systemName: "bubble.left.and.text.bubble.right")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Color.inkSecondary)
                    )
                    .frame(width: 36, height: 36)
                    .tapTarget(layoutWidth: 36, layoutHeight: 36)
            }
            .padding(.trailing, 8)

            Button { showSettings = true } label: {
                Circle()
                    .fill(Color.card)
                    .overlay(Circle().strokeBorder(Color.cardBorder, lineWidth: 1))
                    .overlay(
                        Image(systemName: "gearshape")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(Color.inkSecondary)
                    )
                    .frame(width: 36, height: 36)
                    .tapTarget(layoutWidth: 36, layoutHeight: 36)
            }
        }
        .frame(minHeight: 84)
        .padding(.top, 8)
        .padding(.bottom, 6)
    }

    private var dateEyebrowText: String {
        Date().formatted(.dateTime.weekday(.wide).month(.wide).day()).uppercased()
    }

    private var verdictText: String {
        WeekGrade(score: viewModel.overallScore).verdict
    }

    private func presentFeedback() {
        if MFMailComposeViewController.canSendMail() {
            showFeedback = true
        } else {
            showMailUnavailableAlert = true
        }
    }

    private var recoveryGoalSignature: [Double] {
        guard let goal = workoutGoals.first else { return [] }
        return [goal.sleepGoalHours, Double(goal.weeklySaunaMinutesGoal), Double(goal.weeklyColdMinutesGoal), Double(goal.weeklyRestDaysGoal)]
    }

    private func refresh() {
        viewModel.refresh(
            sessions: sessions,
            workoutGoals: workoutGoals.first,
            income: income,
            bills: bills,
            transactions: transactions,
            savingsAccounts: savingsAccounts,
            retirementAccounts: retirementAccounts,
            nutritionEntries: nutritionEntries,
            nutritionGoal: nutritionGoals.first,
            weightEntries: weightEntries,
            recoveryEntries: recoveryEntries,
            health: health
        )
        refreshWidgetSnapshot()
    }

    /// Publishes today's finances and nutrition to the App Group so the home screen widget
    /// (which can't query SwiftData directly) can show them alongside workouts.
    private func refreshWidgetSnapshot() {
        let periodEnd: Date? = income.map {
            PayPeriodCalculator.currentPayPeriod(nextPayDate: $0.nextPayDate, cadence: $0.cadence).end.addingTimeInterval(1)
        }
        let calendar = Calendar.current
        let caloriesToday = nutritionEntries
            .filter { calendar.isDateInToday($0.date) }
            .reduce(0) { $0 + $1.calories }
        let goal = nutritionGoals.first
        let ouncesToday = waterEntries
            .filter { calendar.isDateInToday($0.date) }
            .reduce(0) { $0 + $1.ounces }

        WidgetSnapshotStore.update { snapshot in
            snapshot.finance = income != nil
                ? FinanceSnapshot(incomeThisPeriod: viewModel.incomeThisPeriod, remainingThisPeriod: viewModel.remainingThisPeriod, periodEnd: periodEnd)
                : nil
            snapshot.nutrition = NutritionSnapshot(caloriesToday: caloriesToday, calorieGoal: viewModel.calorieGoal, updatedAt: Date())
            snapshot.weekScore = WeekScoreSnapshot(score: viewModel.overallScore, verdict: verdictText)
            snapshot.water = (goal?.isWaterTrackingEnabled ?? true)
                ? WaterSnapshot(ouncesToday: ouncesToday, goalOunces: goal?.waterGoalOunces ?? 64, updatedAt: Date())
                : nil
        }
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetSnapshotStore.homeWidgetKind)
    }
}

/// Isolated into its own ViewModifier so the type checker doesn't have to solve one giant
/// modifier-chain expression alongside the rest of OverviewView's body.
private struct TransactionSnapshot: Equatable {
    let id: PersistentIdentifier
    let amount: Double
    let isIncome: Bool
    let date: Date
    let categoryID: PersistentIdentifier?
}

private struct RefreshOnChange: ViewModifier {
    let sessions: [WorkoutSession]
    let transactions: [Transaction]
    let transactionsSnapshot: [TransactionSnapshot]
    let nutritionEntries: [NutritionEntry]
    let incomes: [Income]
    let bills: [Bill]
    let savingsAccounts: [SavingsAccount]
    let retirementCommitted: Double
    let workoutGoals: [WorkoutGoals]
    let recoveryEntries: [RecoveryEntry]
    // Recovery goals are edited in place, so watch their values.
    let recoveryGoalSignature: [Double]
    let nutritionGoals: [NutritionGoals]
    // SwiftData @Model equality is identity-based, so editing an existing NutritionGoals
    // row in place (see NutritionGoalsSettingsView.save()) doesn't change `nutritionGoals`
    // itself. Watch the underlying values directly so edits are picked up without a manual refresh.
    let nutritionCalorieGoal: Double?
    let nutritionWaterGoal: Double?
    let nutritionWaterTrackingEnabled: Bool?
    // Weigh-ins and the weight goal are edited in place too, so watch their values.
    let weightSignature: [Double]
    let healthAuthorized: Bool
    let healthDataVersion: Int
    let refresh: () -> Void

    func body(content: Content) -> some View {
        content
            .onChange(of: sessions) { _, _ in refresh() }
            .onChange(of: transactions) { _, _ in refresh() }
            .onChange(of: transactionsSnapshot) { _, _ in refresh() }
            .onChange(of: nutritionEntries) { _, _ in refresh() }
            .onChange(of: incomes) { _, _ in refresh() }
            .onChange(of: bills) { _, _ in refresh() }
            .onChange(of: savingsAccounts) { _, _ in refresh() }
            .onChange(of: retirementCommitted) { _, _ in refresh() }
            .onChange(of: workoutGoals) { _, _ in refresh() }
            .onChange(of: recoveryEntries) { _, _ in refresh() }
            .onChange(of: recoveryGoalSignature) { _, _ in refresh() }
            .onChange(of: nutritionGoals) { _, _ in refresh() }
            .onChange(of: nutritionCalorieGoal) { _, _ in refresh() }
            .onChange(of: nutritionWaterGoal) { _, _ in refresh() }
            .onChange(of: nutritionWaterTrackingEnabled) { _, _ in refresh() }
            .onChange(of: weightSignature) { _, _ in refresh() }
            .onChange(of: healthAuthorized) { _, _ in refresh() }
            .onChange(of: healthDataVersion) { _, _ in refresh() }
    }
}

// MARK: - Card 1: Week triad

private struct WeekTriadCard: View {
    @ObservedObject var viewModel: OverviewViewModel
    let trackedModules: Set<TrackedModule>
    @Binding var selectedTab: AppTab
    let showBreakdown: () -> Void

    private var trackedScores: [Double] {
        var scores: [Double] = []
        if trackedModules.contains(.finance) { scores.append(viewModel.expenseScore) }
        if trackedModules.contains(.workouts) { scores.append(viewModel.workoutScore) }
        if trackedModules.contains(.nutrition) { scores.append(viewModel.calorieScore) }
        return scores
    }

    private var onTrackCount: Int {
        trackedScores.filter { WeekGrade(score: $0).isOnTrack }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("THIS WEEK")
                    .sectionLabelStyle()
                Spacer()
                Text("\(onTrackCount) of \(trackedScores.count) on track")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.money)
                    .padding(.vertical, 3)
                    .padding(.horizontal, 9)
                    .background(Capsule().fill(Color.moneyTint))
            }

            HStack(spacing: 8) {
                if trackedModules.contains(.finance) {
                    TriadColumn(pillar: .money, symbol: "wallet.bifold", progress: viewModel.expenseScore / 100, label: "Finances", status: statusText(viewModel.expenseScore), grade: WeekGrade(score: viewModel.expenseScore).foodGrade) {
                        selectedTab = .finances
                    }
                }
                if trackedModules.contains(.workouts) {
                    TriadColumn(pillar: .training, symbol: "figure.strengthtraining.traditional", progress: viewModel.workoutScore / 100, label: "Workouts", status: statusText(viewModel.workoutScore), grade: WeekGrade(score: viewModel.workoutScore).foodGrade) {
                        selectedTab = .workouts
                    }
                }
                if trackedModules.contains(.nutrition) {
                    TriadColumn(pillar: .food, symbol: "fork.knife", progress: viewModel.calorieScore / 100, label: "Nutrition", status: statusText(viewModel.calorieScore), grade: WeekGrade(score: viewModel.calorieScore).foodGrade) {
                        selectedTab = .nutrition
                    }
                }
            }

            Button(action: showBreakdown) {
                HStack(spacing: 4) {
                    Text("See what's behind your score")
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.inkSecondary)
                .frame(maxWidth: .infinity, alignment: .center)
                .tapTarget(layoutWidth: nil, layoutHeight: 32)
            }
            .buttonStyle(.plain)
        }
        .cardStyle()
    }

    private func statusText(_ score: Double) -> String {
        WeekGrade(score: score).status
    }
}

private struct TriadColumn: View {
    let pillar: Color
    let symbol: String
    let progress: Double
    let label: String
    let status: String
    let grade: FoodGrade
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                RingGauge(progress: progress, color: pillar, lineWidth: 6, size: 66) {
                    Image(systemName: symbol)
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(pillar)
                }
                Text(label)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.ink)
                HStack(spacing: 5) {
                    GradeBadge(grade: grade, size: 18)
                    Text(status)
                        .font(.system(size: 12))
                        .foregroundStyle(Color.inkTertiary)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Card 2: Pillar rows

private struct PillarRowsCard: View {
    @ObservedObject var viewModel: OverviewViewModel
    let caloriesToday: Double
    let daysToPayday: Int?
    let cards: [OverviewCard]
    @Binding var selectedTab: AppTab

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(cards.enumerated()), id: \.element) { index, card in
                if index > 0 {
                    Divider().overlay(Color.hairline)
                }
                row(for: card)
            }
        }
        .cardStyle()
    }

    @ViewBuilder
    private func row(for card: OverviewCard) -> some View {
        switch card {
        case .financeRow:
            PillarRow(
                pillar: .money,
                label: "FINANCES",
                heroValue: viewModel.remainingThisPeriod.formatted(.currency(code: "USD")),
                supporting: "left · \(daysToPaydayText)"
            ) {
                SegmentedBar(segments: [.init(fraction: moneyFraction, color: .money)], trackColor: .moneyTint)
            } action: {
                selectedTab = .finances
            }
        case .workoutsRow:
            PillarRow(
                pillar: .training,
                label: "WORKOUTS",
                heroValue: viewModel.stepsThisWeek.formatted(),
                supporting: "steps this week",
                visualHeight: nil
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    if !viewModel.weekdayCompletion.isEmpty {
                        WeekdayLabelRow(days: viewModel.weekdayCompletion)
                    }
                    if viewModel.strengthGoal > 0 {
                        WeekTypeRow(label: "STRENGTH", days: viewModel.weekdayCompletion, icon: "figure.strengthtraining.traditional") { $0.hasStrength }
                    }
                    if viewModel.cardioGoal > 0 {
                        WeekTypeRow(label: "CARDIO", days: viewModel.weekdayCompletion, icon: "figure.walk") { $0.hasCardio }
                    }
                }
            } action: {
                selectedTab = .workouts
            }
        case .nutritionRow:
            PillarRow(
                pillar: .food,
                label: "NUTRITION",
                heroValue: "\(max(Int(viewModel.calorieGoal - caloriesToday), 0).formatted())",
                supporting: "left today · \(viewModel.goodCalorieDays) of 7 on target",
                bottomPadding: 4
            ) {
                SegmentedBar(segments: [.init(fraction: foodFraction, color: .food)], trackColor: .foodTint)
            } action: {
                selectedTab = .nutrition
            }
        case .retirementRow:
            RetirementOverviewRow { selectedTab = .retirement }
        case .booksRow:
            BooksOverviewRow { selectedTab = .books }
        case .weekScores:
            EmptyView()
        }
    }

    private var foodFraction: Double {
        viewModel.calorieGoal > 0 ? min(1, caloriesToday / viewModel.calorieGoal) : 0
    }

    private var daysToPaydayText: String {
        guard let daysToPayday else { return "set up income" }
        if daysToPayday <= 1 { return "payday tomorrow" }
        return "\(daysToPayday) days to payday"
    }

    private var moneyFraction: Double {
        let total = max(viewModel.incomeThisPeriod, 1)
        let committed = viewModel.billsAllocationThisPeriod + viewModel.savingsAllocationThisPeriod + viewModel.spendingThisPeriod
        return min(1, max(committed / total, 0))
    }
}

struct PillarRow<Visual: View>: View {
    let pillar: Color
    let label: String
    let heroValue: String
    let supporting: String
    var visualHeight: CGFloat? = 8
    var bottomPadding: CGFloat = 10
    @ViewBuilder var visual: () -> Visual
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    Circle().fill(pillar).frame(width: 9, height: 9)
                    Text(label)
                        .sectionLabelStyle()
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.inkQuaternary)
                }

                HStack(alignment: .lastTextBaseline, spacing: 6) {
                    Text(heroValue)
                        .font(.heroNumeralCard)
                        .foregroundStyle(Color.ink)
                    Text(supporting)
                        .font(.system(size: 14))
                        .foregroundStyle(Color.inkSecondary)
                }

                if let visualHeight {
                    visual()
                        .frame(height: visualHeight)
                } else {
                    visual()
                }
            }
            .padding(.top, 10)
            .padding(.bottom, bottomPadding)
        }
        .buttonStyle(.plain)
    }
}

private struct WeekdayLabelRow: View {
    let days: [DayCompletion]

    var body: some View {
        HStack(spacing: 5) {
            ForEach(days) { day in
                Text(day.date.formatted(.dateTime.weekday(.abbreviated)))
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Color.inkQuaternary)
                    .frame(maxWidth: .infinity)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }
}

private struct WeekTypeRow: View {
    let label: String
    let days: [DayCompletion]
    let icon: String
    let isActive: (DayCompletion) -> Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.inkTertiary)
                .tracking(0.4)

            HStack(spacing: 5) {
                ForEach(days) { day in
                    cell(for: day)
                }
            }
        }
    }

    @ViewBuilder
    private func cell(for day: DayCompletion) -> some View {
        let isFuture = Calendar.current.startOfDay(for: day.date) > Calendar.current.startOfDay(for: Date())
        let active = isActive(day)

        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(active ? Color.training : (isFuture ? Color.ink.opacity(0.04) : Color.ink.opacity(0.06)))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(isFuture && !active ? Color.ink.opacity(0.14) : .clear, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            )
            .overlay(
                Group {
                    if active {
                        Image(systemName: icon)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                    } else if !isFuture {
                        Text("😴")
                            .font(.system(size: 12))
                    }
                }
            )
            .frame(height: 26)
            .frame(maxWidth: .infinity)
    }
}
