import SwiftUI
import SwiftData
import Charts

/// Weight tracking against the goal weight, with a 0–100 progress score.
struct WeightView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WeightEntry.date) private var entries: [WeightEntry]
    @Query private var goals: [NutritionGoals]
    @ObservedObject private var health = HealthKitManager.shared
    @State private var healthReadings: [WeightReading] = []

    // The calorie calculator's saved weight seeds the start weight.
    @AppStorage(TrainingProfile.weightKey) private var calculatorWeight = 0

    @State private var weightText = ""
    @State private var logDate = Date()
    @State private var showGoalSheet = false

    private var goal: NutritionGoals? { goals.first }
    private var hasGoal: Bool { (goal?.goalWeightPounds ?? 0) > 0 && (goal?.startWeightPounds ?? 0) > 0 }

    private var localReadings: [WeightReading] { entries.map { WeightReading(date: $0.date, pounds: $0.pounds) } }

    /// Apple Health weights first; manual entries fill the days Health has nothing for.
    private var readings: [WeightReading] { WeightReading.merged(health: healthReadings, local: localReadings) }

    private var progress: WeightProgress? {
        guard let goal, hasGoal else { return nil }
        return WeightProgressScorer.score(readings: readings, startPounds: goal.startWeightPounds, goalPounds: goal.goalWeightPounds)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if hasGoal {
                    if progress?.reachedGoal == true, goal?.includeWeightInNutrition == true { goalReachedCard }
                    if goal?.includeWeightInNutrition == false { scoringOffNote }
                    scoreCard
                    chartCard
                } else {
                    setupCard
                }
                logCard
                if !readings.isEmpty { historyCard }
                if health.isHealthDataAvailable { healthNote }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .navigationTitle("Weight")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if hasGoal {
                ToolbarItem(placement: .primaryAction) {
                    Button("Goal") { showGoalSheet = true }
                }
            }
        }
        .sheet(isPresented: $showGoalSheet) {
            WeightGoalSheet(currentGuess: readings.first?.pounds ?? (calculatorWeight > 0 ? Double(calculatorWeight) : 160))
        }
        .task {
            // Ask once, the first time someone opens weight tracking.
            if !health.hasRequestedWeightAuthorization { await health.requestWeightAuthorization() }
        }
        .task(id: health.dataVersion) {
            healthReadings = await health.fetchWeightReadings(since: .distantPast)
        }
    }

    // MARK: Cards

    private var setupCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Set a goal weight")
                .font(.rowTitle).foregroundStyle(Color.ink)
            Text("Pick the weight you're working toward and we'll score your progress, pace, and consistency.")
                .font(.rowDetail).foregroundStyle(Color.inkSecondary)
            Button("Set Goal Weight") { showGoalSheet = true }
                .buttonStyle(.borderedProminent)
                .tint(Color.food)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    /// Offered once the goal is hit: stop scoring weight in Nutrition, or keep going to maintain it.
    private var goalReachedCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("You reached your goal weight! 🎉")
                .font(.rowTitle).foregroundStyle(Color.ink)
            Text("You can stop counting weight toward your Nutrition score, or keep it on to reward holding steady at this weight.")
                .font(.rowDetail).foregroundStyle(Color.inkSecondary)
            HStack {
                Button("Stop Scoring") {
                    goal?.includeWeightInNutrition = false
                    try? modelContext.save()
                }
                .buttonStyle(.borderedProminent).tint(Color.food)
                Button("Keep Maintaining") {
                    // Re-base at the goal so the score tracks holding steady.
                    goal?.startWeightPounds = goal?.goalWeightPounds ?? 0
                    goal?.startWeightDate = Date()
                    try? modelContext.save()
                }
                .buttonStyle(.bordered).tint(Color.food)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    private var scoringOffNote: some View {
        HStack {
            Text("Weight isn't counted in your Nutrition score.")
                .font(.rowDetail).foregroundStyle(Color.inkSecondary)
            Spacer()
            Button("Turn On") {
                goal?.includeWeightInNutrition = true
                try? modelContext.save()
            }
            .font(.rowDetail)
        }
        .cardStyle(radius: 18)
    }

    private var scoreCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let progress {
                HStack(spacing: 16) {
                    RingGauge(progress: progress.score / 100, color: .food, lineWidth: 11, size: 96) {
                        VStack(spacing: 0) {
                            Text("\(Int(progress.score.rounded()))")
                                .font(.cardNumeral).foregroundStyle(Color.ink)
                            Text("of 100").font(.system(size: 11)).foregroundStyle(Color.inkTertiary)
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            GradeBadge(grade: progress.grade.foodGrade, size: 28)
                            Text(progress.grade.status).font(.rowTitle).foregroundStyle(Color.ink)
                        }
                        Text("\(String(format: "%.1f", progress.currentPounds)) lb now · goal \(String(format: "%.1f", goal?.goalWeightPounds ?? 0)) lb")
                            .font(.rowDetail).foregroundStyle(Color.inkSecondary)
                        Text(progress.summary.headline)
                            .font(.rowDetail).foregroundStyle(Color.inkSecondary)
                    }
                }
                Divider().overlay(Color.hairline)
                ForEach(progress.components) { c in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(c.name).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ink)
                            Spacer()
                            Text(c.detail).font(.rowDetail).foregroundStyle(Color.inkSecondary)
                        }
                        ProgressView(value: c.isTracked ? c.displayProgress : 0)
                            .tint(Color.food)
                    }
                }
                if let focus = progress.summary.focus {
                    Text(focus).font(.rowDetail).foregroundStyle(Color.inkTertiary)
                }
            } else {
                Text("Log your first weigh-in below to see your score.")
                    .font(.rowDetail).foregroundStyle(Color.inkSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Trend").font(.rowTitle).foregroundStyle(Color.ink)
            if readings.count < 2 {
                Text("Log at least two weigh-ins to see your trend.")
                    .font(.rowDetail).foregroundStyle(Color.inkSecondary)
            } else {
                let goalLb = goal?.goalWeightPounds ?? 0
                Chart {
                    ForEach(readings, id: \.date) { e in
                        LineMark(x: .value("Date", e.date), y: .value("lb", e.pounds))
                            .foregroundStyle(Color.food)
                            .interpolationMethod(.monotone)
                        PointMark(x: .value("Date", e.date), y: .value("lb", e.pounds))
                            .foregroundStyle(Color.food)
                    }
                    RuleMark(y: .value("Goal", goalLb))
                        .foregroundStyle(Color.inkTertiary)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .annotation(position: .top, alignment: .trailing) {
                            Text("Goal").font(.system(size: 10)).foregroundStyle(Color.inkTertiary)
                        }
                }
                .chartYScale(domain: yDomain(goalLb: goalLb))
                .frame(height: 180)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    private func yDomain(goalLb: Double) -> ClosedRange<Double> {
        let values = readings.map(\.pounds) + [goalLb]
        let lo = (values.min() ?? 0) - 2, hi = (values.max() ?? 1) + 2
        return lo...hi
    }

    private var logCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Log weight").font(.rowTitle).foregroundStyle(Color.ink)
            HStack {
                TextField("lb", text: $weightText)
                    .keyboardType(.decimalPad)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 100)
                DatePicker("", selection: $logDate, in: ...Date(), displayedComponents: .date)
                    .labelsHidden()
                Spacer()
                Button("Add") { addEntry() }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.food)
                    .disabled(parsedWeight == nil)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("History").font(.rowTitle).foregroundStyle(Color.ink)
            ForEach(readings.reversed().prefix(30), id: \.date) { e in
                HStack {
                    Text(e.date.formatted(date: .abbreviated, time: .omitted))
                        .font(.rowDetail).foregroundStyle(Color.inkSecondary)
                    if e.isFromHealth {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 10)).foregroundStyle(.pink)
                            .accessibilityLabel("From Apple Health")
                    }
                    Spacer()
                    Text("\(String(format: "%.1f", e.pounds)) lb")
                        .font(.rowTitle).foregroundStyle(Color.ink)
                    if e.canDelete {
                        Button(role: .destructive) { delete(e) } label: {
                            Image(systemName: "trash").font(.system(size: 13))
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Delete weigh-in")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle()
    }

    private var healthNote: some View {
        Text(healthReadings.isEmpty
             ? "Weigh-ins you log here are also saved to Apple Health. If you track weight in Health, it will appear here automatically."
             : "Showing weight from Apple Health. Days without a Health reading use weigh-ins logged here.")
            .font(.rowDetail)
            .foregroundStyle(Color.inkTertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }

    // MARK: Actions

    private var parsedWeight: Double? { WeightLogger.parse(weightText) }

    private func addEntry() {
        guard let pounds = parsedWeight else { return }
        WeightLogger.log(pounds: pounds, on: logDate, entries: entries, context: modelContext)
        weightText = ""
        logDate = Date()
    }

    private func delete(_ reading: WeightReading) {
        let cal = Calendar.current
        for entry in entries where cal.isDate(entry.date, inSameDayAs: reading.date) {
            modelContext.delete(entry)
        }
        try? modelContext.save()
        if reading.isFromHealth {
            Task { await health.deleteOwnWeights(on: reading.date) }
        }
    }
}

// MARK: - Logging

/// Saving a weigh-in, shared by this screen and the Workouts quick-record button.
@MainActor
enum WeightLogger {
    static func parse(_ text: String) -> Double? {
        guard let v = Double(text.replacingOccurrences(of: ",", with: ".")), v >= 50, v <= 700 else { return nil }
        return v
    }

    static func log(pounds: Double, on date: Date, entries: [WeightEntry], context: ModelContext) {
        let cal = Calendar.current
        // One reading per day: replace an existing entry for that date.
        if let existing = entries.first(where: { cal.isDate($0.date, inSameDayAs: date) }) {
            existing.pounds = pounds
        } else {
            let time = cal.dateComponents([.hour, .minute, .second], from: Date())
            let stamp = cal.date(bySettingHour: time.hour ?? 12, minute: time.minute ?? 0, second: time.second ?? 0, of: date) ?? date
            context.insert(WeightEntry(date: stamp, pounds: pounds))
        }
        try? context.save()
        Task { await HealthKitManager.shared.saveWeight(pounds: pounds, date: date) }
    }
}

// MARK: - Goal sheet

private struct WeightGoalSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var goals: [NutritionGoals]

    /// Earliest known weight (Health first, then manual), used to seed the starting weight.
    let currentGuess: Double

    @State private var goalText = ""
    @State private var startText = ""
    @State private var includeInNutrition = true

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    field("Goal weight (lb)", text: $goalText)
                    field("Starting weight (lb)", text: $startText)
                    Toggle("Count in Nutrition score", isOn: $includeInNutrition)
                } footer: {
                    Text("Progress is measured from your starting weight to your goal. Set both to the same number to track maintaining your weight. Use the calorie calculator in Nutrition Goals to see a healthy range for your height.")
                }
            }
            .navigationTitle("Goal Weight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(goal == nil || start == nil)
                }
            }
            .onAppear {
                if let g = goals.first {
                    if g.goalWeightPounds > 0 { goalText = String(format: "%.1f", g.goalWeightPounds) }
                    if g.startWeightPounds > 0 { startText = String(format: "%.1f", g.startWeightPounds) }
                    includeInNutrition = g.includeWeightInNutrition
                }
                if startText.isEmpty {
                    startText = String(format: "%.1f", currentGuess)
                }
            }
        }
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 100)
        }
    }

    private func parse(_ s: String) -> Double? {
        guard let v = Double(s.replacingOccurrences(of: ",", with: ".")), v >= 50, v <= 700 else { return nil }
        return v
    }
    private var goal: Double? { parse(goalText) }
    private var start: Double? { parse(startText) }

    private func save() {
        guard let goalValue = goal, let startValue = start else { return }
        let record: NutritionGoals
        if let existing = goals.first {
            record = existing
        } else {
            record = NutritionGoals()
            modelContext.insert(record)
        }
        if record.startWeightPounds != startValue { record.startWeightDate = Date() }
        record.includeWeightInNutrition = includeInNutrition
        record.goalWeightPounds = goalValue
        record.startWeightPounds = startValue
        record.updatedAt = Date()
        try? modelContext.save()
        dismiss()
    }
}
