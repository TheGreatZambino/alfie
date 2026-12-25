import Foundation

/// Everything the recovery score needs, already reduced to plain values so the math is
/// deterministic and testable without SwiftData or HealthKit.
struct RecoveryInputs {
    /// Monday 00:00 of the week being scored.
    var weekStart: Date
    var now: Date
    /// Hours slept, keyed by the start of the day you woke up. Health wins over manual entries.
    var sleepByDay: [Date: Double] = [:]
    var saunaMinutesThisWeek: Double = 0
    var coldMinutesThisWeek: Double = 0
    /// Start-of-day for every day in the last 14 with a strength or cardio workout.
    var trainingDays: Set<Date> = []
    /// Strength sessions in the last 2 days, for pairing with a cold plunge or a short night.
    var recentStrength: [DateInterval] = []
    var recentColdPlunges: [Date] = []

    var sleepGoalHours: Double = 8
    var saunaGoalMinutes: Int = 0
    var coldGoalMinutes: Int = 0
    var restDaysGoal: Int = 1
}

struct RecoveryAssessment {
    /// 0...100, nil when nothing recovery-related is tracked yet.
    let score: Double?
    let components: [ScoreComponent]
    let tips: [WorkoutRecommendation]
    let averageSleepHours: Double?
    let restDaysLast7: Int
    /// One line for the Overview breakdown, e.g. "7h 30m sleep · 2 rest days · sauna 40/60 min".
    let summary: String
    var isTracked: Bool { score != nil }
}

/// Scores recovery 0–100 from four inputs: sleep against your nightly goal (50%), rest days
/// (20%), sauna minutes (15%) and cold-plunge minutes (15%). Inputs that aren't set up or have
/// no data are left out and the rest re-weighted. Targets follow common research ranges
/// (7–9 hours of sleep, 1–2 rest days a week, roughly an hour of sauna and ten minutes of cold
/// a week), but they are guidance, not medical advice.
enum RecoveryScorer {
    static let weights: [String: Double] = ["Sleep": 0.50, "Rest days": 0.20, "Sauna": 0.15, "Cold plunge": 0.15]
    /// Sensible starting goals offered in settings.
    static let suggestedSleepHours = 8.0
    static let suggestedSaunaMinutes = 60
    static let suggestedColdMinutes = 11
    private static let day: TimeInterval = 86_400

    static func assess(_ input: RecoveryInputs, calendar: Calendar = .current) -> RecoveryAssessment {
        let today = calendar.startOfDay(for: input.now)
        let daysElapsed = max(1, (calendar.dateComponents([.day], from: input.weekStart, to: today).day ?? 0) + 1)
        let fraction = min(1, Double(daysElapsed) / 7)

        var components: [ScoreComponent] = []

        // Sleep: average of the nights logged so far this week.
        let nights = input.sleepByDay.filter { $0.key >= input.weekStart && $0.key <= today && $0.value > 0 }.map(\.value)
        let avgSleep = nights.isEmpty ? nil : nights.reduce(0, +) / Double(nights.count)
        if input.sleepGoalHours > 0, let avg = avgSleep {
            let shortfall = max(0, input.sleepGoalHours - avg) / input.sleepGoalHours
            let credit = max(0, 1 - shortfall * 1.5)
            components.append(ScoreComponent(
                name: "Sleep", progress: credit,
                detail: "\(hours(avg)) avg over \(nights.count) night\(nights.count == 1 ? "" : "s") · goal \(hours(input.sleepGoalHours))"))
        } else {
            components.append(ScoreComponent(name: "Sleep", progress: 0,
                                             detail: input.sleepGoalHours > 0 ? "No sleep logged this week" : "No sleep goal set",
                                             isTracked: false))
        }

        // Rest days: days in the last 7 (today included) with no workout.
        let last7 = (0..<7).compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
        let restDays = last7.filter { !input.trainingDays.contains($0) }.count
        let trainsAtAll = !input.trainingDays.isEmpty
        if input.restDaysGoal > 0, trainsAtAll {
            components.append(ScoreComponent(
                name: "Rest days", progress: min(1, Double(restDays) / Double(input.restDaysGoal)),
                detail: "\(restDays) rest day\(restDays == 1 ? "" : "s") in the last 7 · goal \(input.restDaysGoal)"))
        } else {
            components.append(ScoreComponent(name: "Rest days", progress: 0, detail: "No rest-day goal or no recent training", isTracked: false))
        }

        components.append(paced(name: "Sauna", actual: input.saunaMinutesThisWeek, goal: Double(input.saunaGoalMinutes), fraction: fraction))
        components.append(paced(name: "Cold plunge", actual: input.coldMinutesThisWeek, goal: Double(input.coldGoalMinutes), fraction: fraction))

        // Rest days alone would be a free 100, so recovery only scores once sleep, sauna or cold
        // is being tracked too.
        let tracked = components.filter(\.isTracked)
        let hasActiveInput = tracked.contains { $0.name != "Rest days" }
        let totalWeight = tracked.reduce(0) { $0 + (weights[$1.name] ?? 0) }
        let score: Double? = hasActiveInput && totalWeight > 0
            ? tracked.reduce(0) { $0 + $1.progress * (weights[$1.name] ?? 0) } / totalWeight * 100
            : nil

        var parts: [String] = []
        if let avgSleep, components[0].isTracked { parts.append("\(hours(avgSleep)) sleep") }
        if components[1].isTracked { parts.append("\(restDays) rest day\(restDays == 1 ? "" : "s")") }
        if components[2].isTracked { parts.append("sauna \(Int(input.saunaMinutesThisWeek.rounded()))/\(input.saunaGoalMinutes) min") }
        if components[3].isTracked { parts.append("cold \(Int(input.coldMinutesThisWeek.rounded()))/\(input.coldGoalMinutes) min") }

        return RecoveryAssessment(
            score: score, components: components,
            tips: tips(input, avgSleep: avgSleep, restDays: restDays, today: today, calendar: calendar),
            averageSleepHours: avgSleep, restDaysLast7: restDays,
            summary: parts.joined(separator: " · "))
    }

    private static func paced(name: String, actual: Double, goal: Double, fraction: Double) -> ScoreComponent {
        guard goal > 0 else {
            return ScoreComponent(name: name, progress: 0, detail: "No weekly goal set", isTracked: false)
        }
        let expected = goal * fraction
        let credit = expected > 0 ? min(1, actual / expected) : 1
        return ScoreComponent(name: name, progress: credit,
                              detail: "\(Int(actual.rounded())) of \(Int(goal)) min this week",
                              barProgress: min(1, actual / goal))
    }

    static func hours(_ value: Double) -> String {
        let totalMinutes = Int((value * 60).rounded())
        let h = totalMinutes / 60, m = totalMinutes % 60
        return m == 0 ? "\(h)h" : "\(h)h \(m)m"
    }

    // MARK: Guidance

    private static func tips(_ input: RecoveryInputs, avgSleep: Double?, restDays: Int, today: Date, calendar: Calendar) -> [WorkoutRecommendation] {
        var wins: [WorkoutRecommendation] = []
        var focus: [WorkoutRecommendation] = []
        var tips: [WorkoutRecommendation] = []

        if let avg = avgSleep, input.sleepGoalHours > 0 {
            if avg >= input.sleepGoalHours {
                wins.append(.init(kind: .win, title: "Sleep is on target",
                                  detail: "Averaging \(hours(avg)). Sleep is where most strength and muscle gains are actually made."))
            } else if avg < 7 {
                focus.append(.init(kind: .focus, title: "Sleep is the biggest lever",
                                   detail: "Averaging \(hours(avg)). Under 7 hours slows recovery and strength gains. An earlier, fixed bedtime helps most."))
            }
        }

        let recentTrainingStreak = (0..<7).prefix { offset in
            calendar.date(byAdding: .day, value: -offset, to: today).map(input.trainingDays.contains) ?? false
        }.count
        if input.restDaysGoal > 0, restDays == 0 {
            focus.append(.init(kind: .focus, title: "No rest day this week",
                               detail: "You've trained all of the last 7 days. Take a full rest or an easy walk day to let tissue repair."))
        } else if recentTrainingStreak >= 5 {
            focus.append(.init(kind: .focus, title: "\(recentTrainingStreak) training days in a row",
                               detail: "Plan a lighter day soon. Fatigue builds quietly before performance drops."))
        }

        // A short night after a hard day.
        if let night = input.sleepByDay[today], night > 0, night < 6.5,
           input.recentStrength.contains(where: { $0.end > today.addingTimeInterval(-day) }) {
            focus.append(.init(kind: .focus, title: "Short night after lifting",
                               detail: "\(hours(night)) after a strength session. Go easier on intensity today or trim a few sets."))
        }

        // Cold right after lifting can blunt muscle growth.
        let coldAfterLifting = input.recentColdPlunges.contains { plunge in
            input.recentStrength.contains { plunge >= $0.end && plunge.timeIntervalSince($0.end) < 4 * 3600 }
        }
        if coldAfterLifting {
            tips.append(.init(kind: .tip, title: "Cold plunge right after lifting",
                              detail: "Cold within a few hours of strength work can blunt muscle growth. Save it for rest days or 4+ hours later."))
        }

        if input.saunaGoalMinutes > 0, input.saunaMinutesThisWeek >= Double(input.saunaGoalMinutes) {
            wins.append(.init(kind: .win, title: "Sauna goal hit",
                              detail: "\(Int(input.saunaMinutesThisWeek)) minutes this week. Regular heat helps cardiovascular health and relaxation."))
        }
        if input.coldGoalMinutes > 0, input.coldMinutesThisWeek >= Double(input.coldGoalMinutes) {
            wins.append(.init(kind: .win, title: "Cold plunge goal hit",
                              detail: "\(Int(input.coldMinutesThisWeek)) minutes of cold this week."))
        }
        if input.saunaGoalMinutes == 0 && input.coldGoalMinutes == 0 && avgSleep != nil {
            tips.append(.init(kind: .tip, title: "Add sauna or cold goals",
                              detail: "Optional: roughly \(suggestedSaunaMinutes) minutes of sauna and \(suggestedColdMinutes) of cold a week is a common target. Set them in Workout Goals."))
        }

        return Array((wins + focus + tips).prefix(4))
    }

    // MARK: Readiness (Apple Health)

    enum Readiness: Equatable {
        case primed, steady, strained

        var headline: String {
            switch self {
            case .primed: return "Primed"
            case .steady: return "Steady"
            case .strained: return "Strained"
            }
        }

        var detail: String {
            switch self {
            case .primed: return "HRV and resting heart rate are at or better than your baseline."
            case .steady: return "Within your normal range. Train as planned."
            case .strained: return "HRV is down or resting heart rate is up versus baseline. Consider an easier day."
            }
        }
    }

    /// Compares the latest HRV and resting heart rate with their trailing averages.
    /// Needs at least a week of baseline data; otherwise returns nil.
    static func readiness(hrv: [Date: Double], restingHR: [Date: Double], today: Date, calendar: Calendar = .current) -> Readiness? {
        func compare(_ series: [Date: Double]) -> Double? {
            let recentKeys = series.keys.filter { $0 >= today.addingTimeInterval(-2 * day) }
            let baselineKeys = series.keys.filter { $0 < today.addingTimeInterval(-2 * day) }
            guard baselineKeys.count >= 5, !recentKeys.isEmpty else { return nil }
            let baseline = baselineKeys.compactMap { series[$0] }.reduce(0, +) / Double(baselineKeys.count)
            let recent = recentKeys.compactMap { series[$0] }.reduce(0, +) / Double(recentKeys.count)
            return baseline > 0 ? recent / baseline - 1 : nil
        }
        let hrvChange = compare(hrv)
        let rhrChange = compare(restingHR)
        guard hrvChange != nil || rhrChange != nil else { return nil }
        var strain = 0
        if let hrvChange { if hrvChange < -0.10 { strain += 1 } else if hrvChange > 0.03 { strain -= 1 } }
        if let rhrChange { if rhrChange > 0.05 { strain += 1 } else if rhrChange < -0.02 { strain -= 1 } }
        return strain >= 1 ? .strained : strain <= -1 ? .primed : .steady
    }
}
