import SwiftUI
import SwiftData

struct WorkoutCalendarView: View {
    @Query(sort: \WorkoutSession.date) private var sessions: [WorkoutSession]
    @Query private var workoutGoals: [WorkoutGoals]
    @Query private var recoveryEntries: [RecoveryEntry]
    @ObservedObject private var health = HealthKitManager.shared

    @State private var displayedMonth = Calendar.current.dateInterval(of: .month, for: Date())?.start ?? Date()
    @State private var cardioWorkouts: [CardioWorkout] = []
    @State private var canGoToPreviousMonth = false
    @State private var isLoading = false
    @State private var healthSleep: [Date: Double] = [:]
    @State private var selectedDay: Date?
    @State private var logRequest: LogRequest?

    private let calendar = Calendar.current

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                monthHeader

                weekdayHeader

                calendarGrid

                legend

                monthlySummary
            }
            .padding()
        }
        .navigationTitle("Workout Calendar")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(selectedDay.map { $0.formatted(.dateTime.weekday(.wide).month().day()) } ?? "Log recovery",
                            isPresented: Binding(get: { selectedDay != nil }, set: { if !$0 { selectedDay = nil } }),
                            titleVisibility: .visible) {
            ForEach(RecoveryKind.allCases) { kind in
                Button("Log \(kind.label.lowercased())") {
                    if let day = selectedDay { logRequest = LogRequest(kind: kind, day: day) }
                }
            }
        }
        .sheet(item: $logRequest) { request in
            RecoveryLogSheet(kind: request.kind, date: request.date)
        }
        .task(id: CalendarLoadKey(month: displayedMonth, version: health.dataVersion, authorized: health.isAuthorized)) {
            await loadMonth()
        }
    }

    private var monthHeader: some View {
        HStack {
            Button {
                changeMonth(by: -1)
            } label: {
                Image(systemName: "chevron.left")
                    .tapTarget(layoutWidth: 24, layoutHeight: 24)
            }
            .disabled(!canGoToPreviousMonth || isLoading)

            Spacer()

            Text(displayedMonth.formatted(.dateTime.month(.wide).year()))
                .font(.headline)

            Spacer()

            Button {
                changeMonth(by: 1)
            } label: {
                Image(systemName: "chevron.right")
                    .tapTarget(layoutWidth: 24, layoutHeight: 24)
            }
            .disabled(isCurrentMonth || isLoading)
        }
    }

    private var weekdayHeader: some View {
        HStack {
            ForEach(calendar.veryShortWeekdaySymbols, id: \.self) { symbol in
                Text(symbol)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private var calendarGrid: some View {
        let counts = workoutCounts()
        let recovery = recoveryMarkers()
        let daysInMonth = calendar.range(of: .day, in: .month, for: displayedMonth)?.count ?? 30
        let firstWeekday = calendar.component(.weekday, from: displayedMonth)
        let leadingEmpty = firstWeekday - 1

        return LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 12) {
            ForEach(0..<(leadingEmpty + daysInMonth), id: \.self) { index in
                if index < leadingEmpty {
                    Color.clear.frame(height: 46)
                } else {
                    let day = index - leadingEmpty + 1
                    DayCell(day: day, count: counts[day] ?? 0, isToday: isToday(day), markers: recovery[day] ?? [])
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if let date = calendar.date(bySetting: .day, value: day, of: displayedMonth), date <= Date() {
                                selectedDay = date
                            }
                        }
                }
            }
        }
    }

    private var legend: some View {
        VStack(spacing: 8) {
            HStack(spacing: 16) {
                legendItem { Circle().fill(Color(.systemGray5)).frame(width: 14, height: 14) } label: { "No workout" }
                legendItem { Circle().fill(Color.green).frame(width: 14, height: 14) } label: { "1 workout" }
                legendItem { Image(systemName: "star.fill").foregroundStyle(Color.workoutGold).font(.system(size: 14)) } label: { "2+ workouts" }
            }
            HStack(spacing: 16) {
                ForEach(RecoveryKind.allCases) { kind in
                    legendItem { Circle().fill(kind.color).frame(width: 8, height: 8) } label: {
                        kind == .sleep ? "Sleep goal met" : kind.label
                    }
                }
            }
            Text("Tap a day to log recovery.").font(.caption2).foregroundStyle(.tertiary)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private func legendItem<Symbol: View>(@ViewBuilder symbol: () -> Symbol, label: () -> String) -> some View {
        HStack(spacing: 6) {
            symbol()
            Text(label())
        }
    }

    private var monthSessions: [WorkoutSession] {
        sessions.filter { calendar.isDate($0.date, equalTo: displayedMonth, toGranularity: .month) }
    }

    private var monthCardioWorkouts: [CardioWorkout] {
        cardioWorkouts.filter { calendar.isDate($0.startDate, equalTo: displayedMonth, toGranularity: .month) }
    }

    private var strengthMinutes: Int {
        monthSessions.reduce(0) { $0 + $1.durationMinutes }
    }

    private var cardioMinutes: Int {
        Int(monthCardioWorkouts.reduce(0) { $0 + $1.duration } / 60)
    }

    private var cardioMiles: Double {
        monthCardioWorkouts.reduce(0) { $0 + ($1.distanceMiles ?? 0) }
    }

    private var prCount: Int {
        monthSessions.reduce(0) { $0 + $1.prCount }
    }

    private var hasStrengthGoal: Bool {
        (workoutGoals.first?.weeklyStrengthGoal ?? 0) > 0
    }

    private var hasCardioGoal: Bool {
        (workoutGoals.first?.weeklyCardioGoal ?? 0) > 0
    }

    private var monthlySummary: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("MONTHLY SUMMARY")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                SummaryTile(label: "Total workouts", value: "\(monthSessions.count + monthCardioWorkouts.count)")
                if hasStrengthGoal {
                    SummaryTile(label: "Strength", value: "\(monthSessions.count)")
                }
                if hasCardioGoal {
                    SummaryTile(label: "Cardio", value: "\(monthCardioWorkouts.count)")
                }
            }

            if hasStrengthGoal || hasCardioGoal {
                HStack(spacing: 10) {
                    if hasStrengthGoal {
                        SummaryTile(label: "Strength min", value: "\(strengthMinutes)")
                    }
                    if hasCardioGoal {
                        SummaryTile(label: "Cardio min", value: "\(cardioMinutes)")
                        SummaryTile(label: "Miles", value: String(format: "%.1f", cardioMiles))
                    }
                }
            }

            if prCount > 0 {
                HStack(spacing: 10) {
                    SummaryTile(label: "PRs hit", value: "\(prCount)", accent: .workoutGold)
                }
            }

            if hasRecoveryData {
                Text("RECOVERY")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
                HStack(spacing: 10) {
                    SummaryTile(label: "Avg sleep", value: averageSleepText, accent: RecoveryKind.sleep.color)
                    SummaryTile(label: "Sauna min", value: "\(Int(monthMinutes(.sauna)))", accent: RecoveryKind.sauna.color)
                    SummaryTile(label: "Cold min", value: "\(Int(monthMinutes(.coldPlunge)))", accent: RecoveryKind.coldPlunge.color)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Recovery

    private var monthSleep: [Date: Double] {
        let month = RecoveryData.sleepByDay(health: healthSleep, entries: recoveryEntries, calendar: calendar)
        return month.filter { calendar.isDate($0.key, equalTo: displayedMonth, toGranularity: .month) }
    }

    private var hasRecoveryData: Bool {
        !monthSleep.isEmpty || monthMinutes(.sauna) > 0 || monthMinutes(.coldPlunge) > 0
    }

    private var averageSleepText: String {
        let nights = monthSleep.values.filter { $0 > 0 }
        guard !nights.isEmpty else { return "–" }
        return RecoveryScorer.hours(nights.reduce(0, +) / Double(nights.count))
    }

    private func monthMinutes(_ kind: RecoveryKind) -> Double {
        recoveryEntries
            .filter { $0.kind == kind && calendar.isDate($0.date, equalTo: displayedMonth, toGranularity: .month) }
            .reduce(0) { $0 + $1.minutes }
    }

    /// Recovery dots per day of the displayed month: sleep when the goal is met, plus sauna and cold plunge.
    private func recoveryMarkers() -> [Int: [RecoveryKind]] {
        var markers: [Int: Set<RecoveryKind>] = [:]
        let goal = workoutGoals.first?.sleepGoalHours ?? 8
        for (day, hours) in monthSleep where goal > 0 && hours >= goal {
            markers[calendar.component(.day, from: day), default: []].insert(.sleep)
        }
        for entry in recoveryEntries where entry.kind != .sleep && calendar.isDate(entry.date, equalTo: displayedMonth, toGranularity: .month) {
            markers[calendar.component(.day, from: entry.date), default: []].insert(entry.kind)
        }
        return markers.mapValues { set in RecoveryKind.allCases.filter(set.contains) }
    }

    private func isToday(_ day: Int) -> Bool {
        guard let date = calendar.date(bySetting: .day, value: day, of: displayedMonth) else { return false }
        return calendar.isDateInToday(date)
    }

    private var isCurrentMonth: Bool {
        calendar.isDate(displayedMonth, equalTo: Date(), toGranularity: .month)
    }

    private func changeMonth(by value: Int) {
        guard let newMonth = calendar.date(byAdding: .month, value: value, to: displayedMonth) else { return }
        displayedMonth = newMonth
    }

    private func workoutCounts() -> [Int: Int] {
        var counts: [Int: Int] = [:]
        for session in sessions where calendar.isDate(session.date, equalTo: displayedMonth, toGranularity: .month) {
            counts[calendar.component(.day, from: session.date), default: 0] += 1
        }
        for workout in cardioWorkouts {
            counts[calendar.component(.day, from: workout.startDate), default: 0] += 1
        }
        return counts
    }

    private func loadMonth() async {
        isLoading = true
        defer { isLoading = false }

        if let interval = calendar.dateInterval(of: .month, for: displayedMonth) {
            cardioWorkouts = await health.fetchWorkouts(in: interval)
            // Sleep is keyed by wake day, so widen the window by a day on each side.
            let widened = DateInterval(start: interval.start.addingTimeInterval(-86_400), end: interval.end.addingTimeInterval(86_400))
            healthSleep = await health.fetchSleepHours(in: widened)
        } else {
            cardioWorkouts = []
            healthSleep = [:]
        }

        guard let previousMonth = calendar.date(byAdding: .month, value: -1, to: displayedMonth) else {
            canGoToPreviousMonth = false
            return
        }

        let hasLocalSession = sessions.contains { calendar.isDate($0.date, equalTo: previousMonth, toGranularity: .month) }
        if hasLocalSession {
            canGoToPreviousMonth = true
        } else if let previousInterval = calendar.dateInterval(of: .month, for: previousMonth) {
            let previousCardio = await health.fetchWorkouts(in: previousInterval)
            canGoToPreviousMonth = !previousCardio.isEmpty
        } else {
            canGoToPreviousMonth = false
        }
    }
}

private struct LogRequest: Identifiable {
    let kind: RecoveryKind
    let day: Date
    var id: String { kind.rawValue + day.description }

    /// Noon for past days, so the entry sorts sensibly; now for today.
    var date: Date {
        Calendar.current.isDateInToday(day) ? Date() : (Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day)
    }
}

private struct DayCell: View {
    let day: Int
    let count: Int
    let isToday: Bool
    var markers: [RecoveryKind] = []

    var body: some View {
        VStack(spacing: 3) {
            circle
            HStack(spacing: 3) {
                ForEach(markers) { kind in
                    Circle().fill(kind.color).frame(width: 6, height: 6)
                }
            }
            .frame(height: 6)
        }
    }

    private var circle: some View {
        ZStack {
            if count > 1 {
                Image(systemName: "star.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(Color.workoutGold)
            } else {
                Circle()
                    .fill(count == 1 ? Color.green : Color(.systemGray5))
                    .frame(width: 32, height: 32)
            }
            Text("\(day)")
                .font(.caption)
                .fontWeight(isToday ? .bold : .regular)
                .foregroundStyle(textColor)
        }
        .frame(maxWidth: .infinity)
    }

    private var textColor: Color {
        if count > 1 { return .black }
        if count == 1 { return .white }
        return .primary
    }
}

private struct SummaryTile: View {
    let label: String
    let value: String
    var accent: Color?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(accent ?? Color.primary)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(.systemGray6)))
    }
}

private struct CalendarLoadKey: Equatable {
    let month: Date
    let version: Int
    let authorized: Bool
}
