import Foundation

/// Gathers recovery inputs from logged entries, workouts and Apple Health, so the Overview
/// score, the Recovery screen and the calendar all read the same numbers.
enum RecoveryData {
    /// Monday 00:00 of the week containing `date`.
    static func weekStart(for date: Date, calendar: Calendar = .current) -> Date {
        let today = calendar.startOfDay(for: date)
        let mondayIndex = (calendar.component(.weekday, from: today) + 5) % 7
        return calendar.date(byAdding: .day, value: -mondayIndex, to: today) ?? today
    }

    /// Sleep per wake day: Apple Health when it has the day, otherwise the manual entries.
    static func sleepByDay(health: [Date: Double], entries: [RecoveryEntry], calendar: Calendar = .current) -> [Date: Double] {
        var result: [Date: Double] = [:]
        for entry in entries where entry.kind == .sleep && entry.minutes > 0 {
            result[calendar.startOfDay(for: entry.date), default: 0] += entry.minutes / 60
        }
        for (day, hours) in health where hours > 0 { result[calendar.startOfDay(for: day)] = hours }
        return result
    }

    static func minutes(_ kind: RecoveryKind, in entries: [RecoveryEntry], from start: Date, to end: Date) -> Double {
        entries.filter { $0.kind == kind && $0.date >= start && $0.date < end }.reduce(0) { $0 + $1.minutes }
    }

    static func inputs(
        now: Date = Date(),
        entries: [RecoveryEntry],
        goals: WorkoutGoals?,
        sessions: [WorkoutSession],
        cardioStarts: [Date],
        healthSleep: [Date: Double],
        calendar: Calendar = .current
    ) -> RecoveryInputs {
        let start = weekStart(for: now, calendar: calendar)
        let end = calendar.date(byAdding: .day, value: 7, to: start) ?? now
        let today = calendar.startOfDay(for: now)
        let cutoff = calendar.date(byAdding: .day, value: -14, to: today) ?? today

        var trainingDays = Set<Date>()
        for session in sessions where session.date >= cutoff { trainingDays.insert(calendar.startOfDay(for: session.date)) }
        for date in cardioStarts where date >= cutoff { trainingDays.insert(calendar.startOfDay(for: date)) }

        let twoDaysAgo = now.addingTimeInterval(-2 * 86_400)
        let strength = sessions.filter { $0.date >= twoDaysAgo }
            .map { DateInterval(start: $0.date, end: $0.date.addingTimeInterval(max($0.durationSeconds, 60))) }
        let plunges = entries.filter { $0.kind == .coldPlunge && $0.date >= twoDaysAgo }.map(\.date)

        return RecoveryInputs(
            weekStart: start, now: now,
            sleepByDay: sleepByDay(health: healthSleep, entries: entries, calendar: calendar),
            saunaMinutesThisWeek: minutes(.sauna, in: entries, from: start, to: end),
            coldMinutesThisWeek: minutes(.coldPlunge, in: entries, from: start, to: end),
            trainingDays: trainingDays,
            recentStrength: strength,
            recentColdPlunges: plunges,
            sleepGoalHours: goals?.sleepGoalHours ?? 8,
            saunaGoalMinutes: goals?.weeklySaunaMinutesGoal ?? 0,
            coldGoalMinutes: goals?.weeklyColdMinutesGoal ?? 0,
            restDaysGoal: goals?.weeklyRestDaysGoal ?? 1
        )
    }
}

/// Apple Health inputs for recovery, loaded together.
struct HealthRecoverySnapshot {
    var sleep: [Date: Double] = [:]
    var cardioStarts: [Date] = []
    var hrv: [Date: Double] = [:]
    var restingHR: [Date: Double] = [:]
}

extension RecoveryData {
    /// Last `days` of sleep, workouts, HRV and resting heart rate. Empty when Health isn't authorized.
    @MainActor
    static func loadHealth(_ health: HealthKitManager, now: Date = Date(), days: Int = 35) async -> HealthRecoverySnapshot {
        guard health.isAuthorized else { return HealthRecoverySnapshot() }
        let start = Calendar.current.date(byAdding: .day, value: -days, to: Calendar.current.startOfDay(for: now)) ?? now
        let interval = DateInterval(start: start, end: now)
        async let sleep = health.fetchSleepHours(in: interval)
        async let workouts = health.fetchWorkouts(in: interval)
        async let hrv = health.fetchHRV(in: interval)
        async let rhr = health.fetchRestingHeartRate(in: interval)
        let (s, w, h, r) = await (sleep, workouts, hrv, rhr)
        return HealthRecoverySnapshot(sleep: s, cardioStarts: w.map(\.startDate), hrv: h, restingHR: r)
    }
}
