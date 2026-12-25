import SwiftUI
import SwiftData

// MARK: - Workouts tab tile

/// Recovery score and last night's sleep, linking to the full Recovery screen.
struct RecoveryQuickLookRow: View {
    @Query private var entries: [RecoveryEntry]
    @Query private var goals: [WorkoutGoals]
    @Query private var sessions: [WorkoutSession]
    @ObservedObject private var health = HealthKitManager.shared
    @State private var snapshot = HealthRecoverySnapshot()

    private var assessment: RecoveryAssessment {
        RecoveryScorer.assess(RecoveryData.inputs(entries: entries, goals: goals.first, sessions: sessions,
                                                  cardioStarts: snapshot.cardioStarts, healthSleep: snapshot.sleep))
    }

    var body: some View {
        let result = assessment
        NavigationLink {
            RecoveryView()
        } label: {
            HStack(spacing: 14) {
                RingGauge(progress: (result.score ?? 0) / 100, color: .training, lineWidth: 7, size: 56) {
                    Text(result.score.map { "\(Int($0.rounded()))" } ?? "–")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.ink)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("RECOVERY").sectionLabelStyle()
                    Text(result.score.map { WeekGrade(score: $0).status } ?? "Set up recovery")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.ink)
                    Text(result.summary.isEmpty ? "Track sleep, sauna and cold plunge." : result.summary)
                        .font(.rowDetail)
                        .foregroundStyle(Color.inkSecondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.inkTertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardStyle(radius: 20)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .task(id: health.dataVersion) { snapshot = await RecoveryData.loadHealth(health, days: 14) }
    }
}

// MARK: - Recovery screen

struct RecoveryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \RecoveryEntry.date, order: .reverse) private var entries: [RecoveryEntry]
    @Query private var goals: [WorkoutGoals]
    @Query private var sessions: [WorkoutSession]
    @ObservedObject private var health = HealthKitManager.shared
    @State private var snapshot = HealthRecoverySnapshot()
    @State private var logging: RecoveryKind?

    private var inputs: RecoveryInputs {
        RecoveryData.inputs(entries: entries, goals: goals.first, sessions: sessions,
                            cardioStarts: snapshot.cardioStarts, healthSleep: snapshot.sleep)
    }

    var body: some View {
        let input = inputs
        let result = RecoveryScorer.assess(input)
        let calendar = Calendar.current
        ScrollView {
            VStack(spacing: 14) {
                scoreCard(result)
                logButtons
                weekStrip(input: input, calendar: calendar)
                if !result.components.filter(\.isTracked).isEmpty { breakdown(result) }
                readinessCard(calendar: calendar)
                if !result.tips.isEmpty { tipsCard(result.tips) }
                historyCard
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
        }
        .background(Color.paper)
        .navigationTitle("Recovery")
        .navigationBarTitleDisplayMode(.inline)
        .tint(.training)
        .task(id: health.dataVersion) { snapshot = await RecoveryData.loadHealth(health) }
        .sheet(item: $logging) { kind in
            RecoveryLogSheet(kind: kind, date: Date())
        }
    }

    private func scoreCard(_ result: RecoveryAssessment) -> some View {
        HStack(spacing: 18) {
            RingGauge(progress: (result.score ?? 0) / 100, color: .training, lineWidth: 10, size: 92) {
                VStack(spacing: 0) {
                    Text(result.score.map { "\(Int($0.rounded()))" } ?? "–")
                        .font(.heroNumeralCard)
                        .foregroundStyle(Color.ink)
                    Text("of 100").font(.system(size: 10)).foregroundStyle(Color.inkTertiary)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("THIS WEEK").sectionLabelStyle()
                if let score = result.score {
                    let summary = PillarSummary.make(score: score, components: result.components.filter(\.isTracked))
                    Text(summary.headline).font(.rowTitle).foregroundStyle(Color.ink)
                    Text("Counts toward your Workouts score.").font(.rowDetail).foregroundStyle(Color.inkSecondary)
                } else {
                    Text("Nothing tracked yet").font(.rowTitle).foregroundStyle(Color.ink)
                    Text("Log sleep, sauna or cold plunge, or set goals in Workout Goals, to start scoring recovery.")
                        .font(.rowDetail).foregroundStyle(Color.inkSecondary)
                }
            }
            Spacer(minLength: 0)
        }
        .cardStyle()
    }

    private var logButtons: some View {
        HStack(spacing: 10) {
            ForEach(RecoveryKind.allCases) { kind in
                Button { logging = kind } label: {
                    VStack(spacing: 6) {
                        Image(systemName: kind.symbol).font(.system(size: 18)).foregroundStyle(kind.color)
                        Text("Log \(kind.label.lowercased())").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.ink)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                    .cardStyle(radius: 18)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func weekStrip(input: RecoveryInputs, calendar: Calendar) -> some View {
        let today = calendar.startOfDay(for: Date())
        let days = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: input.weekStart) }
        let goal = goals.first?.sleepGoalHours ?? 8
        return VStack(alignment: .leading, spacing: 10) {
            Text("SLEEP THIS WEEK").sectionLabelStyle()
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(days, id: \.self) { day in
                    let hours = input.sleepByDay[day] ?? 0
                    VStack(spacing: 4) {
                        Text(hours > 0 ? String(format: "%.1f", hours) : (day > today ? "" : "–"))
                            .font(.system(size: 10, weight: .medium)).foregroundStyle(Color.inkTertiary)
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(hours >= goal && goal > 0 ? RecoveryKind.sleep.color : RecoveryKind.sleep.color.opacity(0.4))
                            .frame(height: max(4, CGFloat(min(hours, 10) / 10) * 70))
                            .frame(maxHeight: 70, alignment: .bottom)
                        Text(day.formatted(.dateTime.weekday(.narrow)))
                            .font(.system(size: 11, weight: day == today ? .bold : .regular))
                            .foregroundStyle(day == today ? Color.ink : Color.inkTertiary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 104, alignment: .bottom)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(radius: 20)
    }

    private func breakdown(_ result: RecoveryAssessment) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("HOW IT'S SCORED").sectionLabelStyle()
            ForEach(result.components.filter(\.isTracked)) { row in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(row.name).font(.rowTitle).foregroundStyle(Color.ink)
                        Spacer()
                        Text("\(Int((row.progress * 100).rounded()))%").font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.inkSecondary)
                    }
                    ProgressView(value: row.displayProgress).tint(.training)
                    Text(row.detail).font(.rowDetail).foregroundStyle(Color.inkSecondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(radius: 20)
    }

    @ViewBuilder
    private func readinessCard(calendar: Calendar) -> some View {
        let today = calendar.startOfDay(for: Date())
        if let readiness = RecoveryScorer.readiness(hrv: snapshot.hrv, restingHR: snapshot.restingHR, today: today) {
            VStack(alignment: .leading, spacing: 6) {
                Text("READINESS").sectionLabelStyle()
                Text(readiness.headline).font(.system(size: 17, weight: .bold, design: .rounded)).foregroundStyle(Color.ink)
                Text(readiness.detail).font(.rowDetail).foregroundStyle(Color.inkSecondary)
                Text("From Apple Health HRV and resting heart rate versus your last month. Not scored.")
                    .font(.system(size: 11)).foregroundStyle(Color.inkTertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardStyle(radius: 20)
        }
    }

    private func tipsCard(_ tips: [WorkoutRecommendation]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("GUIDANCE").sectionLabelStyle()
            ForEach(tips) { tip in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: tip.kind == .win ? "checkmark.circle.fill" : tip.kind == .focus ? "exclamationmark.circle.fill" : "lightbulb.fill")
                        .foregroundStyle(tip.kind == .win ? Color.green : Color.training)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tip.title).font(.rowTitle).foregroundStyle(Color.ink)
                        Text(tip.detail).font(.rowDetail).foregroundStyle(Color.inkSecondary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(radius: 20)
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("LOGGED").sectionLabelStyle()
            if entries.isEmpty {
                Text("Nothing logged yet. Sleep from Apple Health shows up automatically.")
                    .font(.rowDetail).foregroundStyle(Color.inkSecondary)
            }
            ForEach(entries.prefix(15)) { entry in
                HStack {
                    Image(systemName: entry.kind.symbol).foregroundStyle(entry.kind.color).frame(width: 24)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(entry.kind.label).font(.rowTitle).foregroundStyle(Color.ink)
                        Text(entry.date.formatted(.dateTime.weekday(.abbreviated).month().day())).font(.rowDetail).foregroundStyle(Color.inkSecondary)
                    }
                    Spacer()
                    Text(entry.kind == .sleep ? RecoveryScorer.hours(entry.minutes / 60) : "\(Int(entry.minutes)) min")
                        .font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(Color.ink)
                    Button(role: .destructive) {
                        modelContext.delete(entry)
                        try? modelContext.save()
                    } label: {
                        Image(systemName: "trash").font(.system(size: 13)).foregroundStyle(Color.inkTertiary)
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, 6)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(radius: 20)
    }
}

// MARK: - Logging

/// Logs a sleep night, sauna session or cold plunge for a day.
struct RecoveryLogSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    let kind: RecoveryKind
    @State var date: Date
    @State private var hours = 7
    @State private var minutes = 30
    @State private var sessionMinutes = 20

    init(kind: RecoveryKind, date: Date) {
        self.kind = kind
        _date = State(initialValue: date)
        _sessionMinutes = State(initialValue: kind == .coldPlunge ? 3 : 20)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if kind == .sleep {
                        Stepper("Hours: \(hours)", value: $hours, in: 0...16)
                        Stepper("Minutes: \(minutes)", value: $minutes, in: 0...55, step: 5)
                        DatePicker("Woke up on", selection: $date, in: ...Date(), displayedComponents: .date)
                    } else {
                        Stepper("Duration: \(sessionMinutes) min", value: $sessionMinutes, in: 1...120)
                        DatePicker("When", selection: $date, in: ...Date())
                    }
                } footer: {
                    if kind == .sleep {
                        Text("Days with Apple Health sleep use Health's number instead of a manual entry.")
                    }
                }
            }
            .navigationTitle("Log \(kind.label.lowercased())")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(total <= 0) }
            }
        }
        .presentationDetents([.medium])
    }

    private var total: Double { kind == .sleep ? Double(hours * 60 + minutes) : Double(sessionMinutes) }

    private func save() {
        modelContext.insert(RecoveryEntry(kind: kind, date: date, minutes: total))
        try? modelContext.save()
        dismiss()
    }
}
