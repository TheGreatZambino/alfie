import SwiftUI
import SwiftData

// MARK: - Data

/// Gathers food, workouts and weight, and hands the resulting fuel report to its content.
struct FuelingReader<Content: View>: View {
    @Query(sort: \NutritionEntry.date) private var entries: [NutritionEntry]
    @Query private var sessions: [WorkoutSession]
    @Query(sort: \WeightEntry.date) private var weights: [WeightEntry]
    @Query private var goals: [NutritionGoals]
    @ObservedObject private var health = HealthKitManager.shared
    @AppStorage("calorieCalc.goal") private var calculatorGoal: CalorieCalcGoal = .maintain

    @State private var healthWorkouts: [CardioWorkout] = []
    @State private var healthWeights: [WeightReading] = []

    /// A single day to report on; nil reports on the recent window.
    var day: Date?
    @ViewBuilder var content: (FuelReport, FuelDay?) -> Content

    var body: some View {
        let report = makeReport()
        content(report.0, report.1)
            .task(id: health.dataVersion) { await loadHealth() }
    }

    private func loadHealth() async {
        let calendar = Calendar.current
        let anchor = calendar.startOfDay(for: day ?? Date())
        let back = day == nil ? FuelingAnalyzer.windowDays : 1
        let start = calendar.date(byAdding: .day, value: -back, to: anchor) ?? anchor
        let end = calendar.date(byAdding: .day, value: 1, to: anchor) ?? anchor
        healthWorkouts = await health.fetchWorkouts(in: DateInterval(start: start, end: end))
        healthWeights = await health.fetchWeightReadings(since: .distantPast)
    }

    private func makeReport() -> (FuelReport, FuelDay?) {
        let foods = entries.map {
            FuelFood(date: $0.date, meal: $0.mealType, calories: $0.calories, protein: $0.proteinGrams, carbs: $0.carbsGrams)
        }
        let workouts = sessions.map {
            FuelWorkout(start: $0.date, duration: $0.durationSeconds, activeCalories: nil, isLoggedInApp: true)
        } + healthWorkouts.map {
            FuelWorkout(start: $0.startDate, duration: $0.duration, activeCalories: $0.activeCalories, isLoggedInApp: false)
        }

        let readings = WeightReading.merged(health: healthWeights, local: weights.map { WeightReading(date: $0.date, pounds: $0.pounds) })
        var profile = TrainingProfile.load()
        let bodyweight = readings.last?.pounds ?? profile?.weightPounds
        // Prefer the latest weigh-in over the weight typed into the calculator.
        if let saved = profile, let bodyweight {
            profile = TrainingProfile(sex: saved.sex, age: saved.age, heightInches: saved.heightInches, weightPounds: bodyweight)
        }

        let fallback: WeightDirection
        switch calculatorGoal {
        case .lose: fallback = .lose
        case .maintain: fallback = .maintain
        case .gain: fallback = .gain
        }
        let direction = WeightDirection.from(current: bodyweight, goal: goals.first?.goalWeightPounds ?? 0, fallback: fallback)

        let report = FuelingAnalyzer.report(foods: foods, workouts: workouts, profile: profile, bodyweight: bodyweight, direction: direction)
        let single = day.map {
            FuelingAnalyzer.day($0, foods: foods, workouts: workouts, profile: profile, bodyweight: bodyweight)
        }
        return (report, single)
    }
}

// MARK: - Formatting

private func calories(_ value: Double) -> String { Int(value.rounded()).formatted() }

private func signedCalories(_ value: Double) -> String {
    (value >= 0 ? "+" : "−") + calories(abs(value))
}

private func perPoundText(_ value: Double?) -> String {
    value.map { String(format: "%.2f", $0) } ?? "—"
}

private extension FuelStatus {
    var color: Color {
        switch self {
        case .onTrack: return .money
        case .under, .over, .lowProtein: return .training
        case .noWorkouts, .noFood, .needsDetails: return .ink
        }
    }

    var symbol: String {
        switch self {
        case .onTrack: return "checkmark.circle.fill"
        case .under: return "arrow.down.circle.fill"
        case .over: return "arrow.up.circle.fill"
        case .lowProtein: return "exclamationmark.circle.fill"
        case .noWorkouts, .noFood, .needsDetails: return "info.circle"
        }
    }
}

// MARK: - Workouts tab quick look

/// Fueling status and weight, side by side.
struct FuelingQuickLookRow: View {
    @AppStorage(TrackedModule.storageKey) private var trackedModulesRaw = TrackedModule.defaultRawValue

    var body: some View {
        if TrackedModule.set(fromRawValue: trackedModulesRaw).contains(.nutrition) {
            HStack(spacing: 10) {
                NavigationLink {
                    FuelingDetailView()
                } label: {
                    FuelingReader { report, _ in
                        FuelingTile(report: report)
                    }
                }
                .buttonStyle(.plain)

                WeightTile()
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct FuelingTile: View {
    let report: FuelReport

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("FUELING").sectionLabelStyle()
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.inkTertiary)
            }
            HStack(spacing: 6) {
                Image(systemName: report.status.symbol)
                Text(report.status.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .font(.system(size: 17, weight: .bold, design: .rounded))
            .foregroundStyle(report.status.color)

            Text(details)
                .font(.rowDetail)
                .foregroundStyle(Color.inkSecondary)
            Spacer(minLength: 0)
            if report.incompleteDays > 0 {
                Text("\(report.incompleteDays) of \(report.days.count) days incomplete")
                    .font(.rowDetail)
                    .foregroundStyle(Color.food)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardStyle(radius: 20)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var details: String {
        if report.days.allSatisfy(\.isEmpty) { return "Log food to see a read tomorrow." }
        guard let training = report.training else { return "No workouts in the last 4 weeks." }
        var lines: [String] = []
        if let balance = training.balance {
            lines.append("\(signedCalories(balance)) cal vs burn")
        } else {
            lines.append("\(calories(training.calories)) cal a day")
        }
        if let protein = report.perPound(training.protein) {
            lines.append("\(perPoundText(protein)) g protein/lb")
        }
        lines.append("on training days")
        return lines.joined(separator: "\n")
    }
}

private struct WeightTile: View {
    @Query(sort: \WeightEntry.date) private var entries: [WeightEntry]
    @Query private var goals: [NutritionGoals]
    @ObservedObject private var health = HealthKitManager.shared
    @State private var healthReadings: [WeightReading] = []
    @State private var showLog = false

    private var latest: WeightReading? {
        WeightReading.merged(health: healthReadings, local: entries.map { WeightReading(date: $0.date, pounds: $0.pounds) }).last
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            NavigationLink {
                WeightView()
            } label: {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("WEIGHT").sectionLabelStyle()
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.inkTertiary)
                    }
                    HStack(alignment: .lastTextBaseline, spacing: 3) {
                        Text(latest.map { String(format: "%.1f", $0.pounds) } ?? "—")
                            .font(.cardNumeral)
                            .foregroundStyle(Color.ink)
                        Text("lb")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.inkTertiary)
                    }
                    Text(goalText)
                        .font(.rowDetail)
                        .foregroundStyle(Color.inkSecondary)
                }
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)

            Spacer(minLength: 0)

            Button {
                showLog = true
            } label: {
                Label("Record weight", systemImage: "plus")
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(Color.food)
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .background(Capsule().fill(Color.foodTint))
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardStyle(radius: 20)
        .sheet(isPresented: $showLog) {
            LogWeightSheet(lastPounds: latest?.pounds)
        }
        .task(id: health.dataVersion) {
            healthReadings = await health.fetchWeightReadings(since: .distantPast)
        }
    }

    private var goalText: String {
        let goal = goals.first?.goalWeightPounds ?? 0
        guard goal > 0 else { return "Tap to set a goal" }
        guard let latest else { return "Goal \(String(format: "%.1f", goal)) lb" }
        let remaining = abs(goal - latest.pounds)
        if remaining <= WeightProgressScorer.goalTolerance { return "At your goal" }
        return "\(String(format: "%.1f", remaining)) lb to goal of \(String(format: "%.0f", goal))"
    }
}

private struct LogWeightSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var entries: [WeightEntry]
    @ObservedObject private var health = HealthKitManager.shared

    let lastPounds: Double?
    @State private var text = ""
    @State private var date = Date()
    @FocusState private var focused: Bool

    private var pounds: Double? { WeightLogger.parse(text) }

    var body: some View {
        NavigationStack {
            Form {
                HStack {
                    Text("Weight (lb)")
                    Spacer()
                    TextField(lastPounds.map { String(format: "%.1f", $0) } ?? "0", text: $text)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .focused($focused)
                        .frame(width: 100)
                }
                DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)
            }
            .navigationTitle("Record Weight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let pounds else { return }
                        WeightLogger.log(pounds: pounds, on: date, entries: entries, context: modelContext)
                        dismiss()
                    }
                    .disabled(pounds == nil)
                }
            }
        }
        .presentationDetents([.height(260)])
        .task {
            focused = true
            if !health.hasRequestedWeightAuthorization { await health.requestWeightAuthorization() }
        }
    }
}

// MARK: - Detail

struct FuelingDetailView: View {
    var body: some View {
        ScrollView {
            FuelingReader { report, _ in
                VStack(spacing: 14) {
                    verdictCard(report)
                    if !report.days.isEmpty {
                        comparisonCard(report)
                        mealsCard(report)
                        loggingCard(report)
                        weightCard(report)
                    }
                    Text("Burn is an estimate: resting burn × \(FuelingAnalyzer.dailyLivingMultiplier.formatted()) for daily living, plus your workouts. Workouts with no calories from a watch are estimated from their length. Today isn't included until it's over.")
                        .font(.rowDetail)
                        .foregroundStyle(Color.inkTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        .background(Color.paper)
        .navigationTitle("Fueling")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func verdictCard(_ report: FuelReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("LAST \(report.days.count) DAYS").sectionLabelStyle()
            HStack(spacing: 8) {
                Image(systemName: report.status.symbol)
                Text(report.status.headline)
            }
            .font(.system(size: 22, weight: .bold, design: .rounded))
            .foregroundStyle(report.status.color)
            Text(verdictText(report))
                .font(.system(size: 14))
                .foregroundStyle(Color.inkSecondary)
        }
        .cardStyle()
    }

    private func verdictText(_ report: FuelReport) -> String {
        switch report.status {
        case .noFood: return "Log what you eat and a comparison appears once the day is over."
        case .noWorkouts: return "There are no workouts in this stretch to compare against."
        case .needsDetails:
            return "Fill in sex, age and height in the calorie calculator (Settings, then Nutrition Goals) to estimate your burn."
        default: break
        }
        guard let training = report.training, let balance = training.balance else { return "" }
        var text = "On training days you eat \(calories(training.calories)) and burn about \(calories(training.burn ?? 0)) (\(signedCalories(balance)))."
        let range = report.direction.balanceRange
        text += " For \(report.direction.label), on track is \(signedCalories(range.lowerBound)) to \(signedCalories(range.upperBound))."
        if let protein = report.perPound(training.protein) {
            text += " Protein is \(perPoundText(protein)) g per lb; aim for at least \(perPoundText(FuelingAnalyzer.proteinPerPound))."
        }
        if report.incompleteDays > 0 {
            text += " \(report.incompleteDays) incomplete days pull these averages down."
        }
        return text
    }

    private func comparisonCard(_ report: FuelReport) -> some View {
        let columns = FuelDayKind.allCases.map { (kind: $0, averages: report.averages(report.days(of: $0))) }
        func row(_ title: String, _ value: @escaping (FuelAverages) -> String) -> some View {
            GridRow {
                Text(title)
                    .font(.rowDetail)
                    .foregroundStyle(Color.inkSecondary)
                    .gridColumnAlignment(.leading)
                ForEach(columns, id: \.kind) { column in
                    Text(column.averages.map(value) ?? "—")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.ink)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
        return VStack(alignment: .leading, spacing: 12) {
            Text("Overall intake").font(.rowTitle).foregroundStyle(Color.ink)
            Grid(horizontalSpacing: 8, verticalSpacing: 9) {
                GridRow {
                    Text("Daily average").font(.rowDetail).foregroundStyle(Color.inkTertiary)
                    ForEach(columns, id: \.kind) { column in
                        Text("\(column.kind.label) (\(column.averages?.days ?? 0))")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.inkTertiary)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
                row("Calories eaten") { calories($0.calories) }
                row("Est. burn") { $0.burn.map(calories) ?? "—" }
                row("Difference") { $0.balance.map(signedCalories) ?? "—" }
                row("Protein (g)") { calories($0.protein) }
                row("Protein g/lb") { perPoundText(report.perPound($0.protein)) }
                row("Carbs g/lb") { perPoundText(report.perPound($0.carbs)) }
            }
            Text("Hard days are \(Int(FuelingAnalyzer.hardCalories))+ workout calories or \(Int(FuelingAnalyzer.hardMinutes))+ minutes.")
                .font(.rowDetail)
                .foregroundStyle(Color.inkTertiary)
        }
        .cardStyle()
    }

    private func mealsCard(_ report: FuelReport) -> some View {
        let rest = report.days(of: .rest)
        return VStack(alignment: .leading, spacing: 12) {
            Text("By meal").font(.rowTitle).foregroundStyle(Color.ink)
            ForEach(MealType.allCases) { meal in
                let logged = report.days.filter { $0.meals[meal] != nil }.count
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Label(meal.displayName, systemImage: meal.systemImage)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.ink)
                        Spacer()
                        Text("logged \(logged) of \(report.days.count) days")
                            .font(.rowDetail)
                            .foregroundStyle(Color.inkTertiary)
                    }
                    mealLine("Training days", report.mealAverage(meal, over: report.trainingDays))
                    mealLine("Rest days", report.mealAverage(meal, over: rest))
                }
                if meal != MealType.allCases.last { Divider().overlay(Color.hairline) }
            }
        }
        .cardStyle()
    }

    private func mealLine(_ title: String, _ intake: MealIntake?) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(intake.map { "\(calories($0.calories)) cal · \(calories($0.protein)) g protein" } ?? "—")
        }
        .font(.rowDetail)
        .foregroundStyle(Color.inkSecondary)
    }

    private func loggingCard(_ report: FuelReport) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Logging habit").font(.rowTitle).foregroundStyle(Color.ink)
            Text("\(report.days.count - report.incompleteDays) of \(report.days.count) days look complete (at least \(FuelingAnalyzer.completeMealCount) meals and \(calories(FuelingAnalyzer.completeCalories)) cal).")
                .font(.rowDetail)
                .foregroundStyle(Color.inkSecondary)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 5) {
                ForEach(report.days) { day in
                    Text(day.date.formatted(.dateTime.day()))
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(day.isIncomplete ? Color.inkSecondary : Color.card)
                        .frame(maxWidth: .infinity, minHeight: 30)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(day.isEmpty ? Color.fill : day.isIncomplete ? Color.foodTint : Color.food)
                        )
                        .overlay(alignment: .bottom) {
                            if day.kind != .rest {
                                Circle()
                                    .fill(day.isIncomplete ? Color.training : Color.card)
                                    .frame(width: 4, height: 4)
                                    .padding(.bottom, 2)
                            }
                        }
                        .accessibilityLabel("\(day.date.formatted(date: .abbreviated, time: .omitted)), \(day.isEmpty ? "nothing logged" : day.isIncomplete ? "incomplete" : "complete")\(day.kind == .rest ? "" : ", workout")")
                }
            }
            Text("Solid: complete · Light: partial · Grey: nothing · Dot: workout")
                .font(.rowDetail)
                .foregroundStyle(Color.inkTertiary)
        }
        .cardStyle()
    }

    private func weightCard(_ report: FuelReport) -> some View {
        NavigationLink {
            WeightView()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Check it against your weight").font(.rowTitle).foregroundStyle(Color.ink)
                    Text("If your weight trend disagrees with the calories above, trust the scale: food is missing or the burn estimate is off.")
                        .font(.rowDetail)
                        .foregroundStyle(Color.inkSecondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.inkTertiary)
            }
            .cardStyle()
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Workout detail

/// What was eaten on the day of one workout.
struct FuelThatDayCard: View {
    let date: Date
    @AppStorage(TrackedModule.storageKey) private var trackedModulesRaw = TrackedModule.defaultRawValue

    var body: some View {
        if TrackedModule.set(fromRawValue: trackedModulesRaw).contains(.nutrition) {
            FuelingReader(day: date) { report, day in
                if let day { card(day, report: report) }
            }
        }
    }

    private func card(_ day: FuelDay, report: FuelReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Fuel that day").font(.rowTitle).foregroundStyle(Color.ink)
                Spacer()
                if !day.isEmpty {
                    ShareCardButton(tint: .food, shareTitle: "My day of eating") { eatingCard(day, report: report) }
                        .foregroundStyle(Color.food)
                }
            }
            if day.isEmpty {
                Text("No food logged for this day.")
                    .font(.rowDetail)
                    .foregroundStyle(Color.inkSecondary)
            } else {
                Text(summary(day, report: report))
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.ink)
                verdictRow(day, report: report)
                ForEach(MealType.allCases) { meal in
                    HStack {
                        Text(meal.displayName)
                        Spacer()
                        Text(day.meals[meal].map { "\(calories($0.calories)) cal · \(calories($0.protein)) g protein" } ?? "Not logged")
                    }
                    .font(.rowDetail)
                    .foregroundStyle(Color.inkSecondary)
                }
            }
            if day.isIncomplete {
                Text("This day looks incomplete. Log the rest for a truer picture.")
                    .font(.rowDetail)
                    .foregroundStyle(Color.food)
            }
        }
        .cardStyle()
    }

    private func eatingCard(_ day: FuelDay, report: FuelReport) -> EatingShareCard {
        EatingShareCard(
            date: day.date, calories: calories(day.calories), protein: calories(day.protein), carbs: calories(day.carbs),
            verdict: day.verdict(direction: report.direction)?.label,
            meals: MealType.allCases.compactMap { meal in
                day.meals[meal].map { .init(name: meal.displayName, detail: "\(calories($0.calories)) cal · \(calories($0.protein)) g protein") }
            }
        )
    }

    @ViewBuilder
    private func verdictRow(_ day: FuelDay, report: FuelReport) -> some View {
        if let verdict = day.verdict(direction: report.direction), let balance = day.balance, let burn = day.burn {
            let color: Color = verdict == .proper ? .money : .training
            let symbol = verdict == .proper ? "checkmark.circle.fill" : (verdict == .under ? "arrow.down.circle.fill" : "arrow.up.circle.fill")
            VStack(alignment: .leading, spacing: 2) {
                Label(verdict.label, systemImage: symbol)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(color)
                Text("\(calories(day.calories)) eaten vs about \(calories(burn)) burned (\(signedCalories(balance)) cal), counting \(workoutSummary(day)). Target for \(report.direction.label): \(signedCalories(report.direction.balanceRange.lowerBound)) to \(signedCalories(report.direction.balanceRange.upperBound)).")
                    .font(.rowDetail)
                    .foregroundStyle(Color.inkSecondary)
            }
        } else {
            Text("Add your body details to see whether this day was fueled well.")
                .font(.rowDetail)
                .foregroundStyle(Color.inkSecondary)
        }
    }

    private func workoutSummary(_ day: FuelDay) -> String {
        guard day.workoutCount > 0 else { return "no workouts" }
        let noun = day.workoutCount == 1 ? "workout" : "workouts"
        return "\(day.workoutCount) \(noun) (\(calories(day.workoutCalories)) cal\(day.isBurnEstimated ? ", estimated" : ""))"
    }

    private func summary(_ day: FuelDay, report: FuelReport) -> String {
        var text = "\(calories(day.calories)) cal · \(calories(day.protein)) g protein"
        if let protein = report.perPound(day.protein) { text += " (\(perPoundText(protein)) g/lb)" }
        return text
    }
}
