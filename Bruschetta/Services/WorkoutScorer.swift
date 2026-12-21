import Foundation

// MARK: - Result types

struct WorkoutRecommendation: Identifiable, Equatable {
    enum Kind { case win, focus, tip }
    let kind: Kind
    let title: String
    let detail: String
    var id: String { title }
}

enum StrengthLevel: Int, CaseIterable, Comparable {
    case beginner, novice, intermediate, advanced, elite

    static func < (lhs: StrengthLevel, rhs: StrengthLevel) -> Bool { lhs.rawValue < rhs.rawValue }

    var label: String {
        switch self {
        case .beginner: return "Beginner"
        case .novice: return "Novice"
        case .intermediate: return "Intermediate"
        case .advanced: return "Advanced"
        case .elite: return "Elite"
        }
    }
}

struct LiftStanding: Equatable {
    let level: StrengthLevel
    /// Estimated 1RM (lb) needed for the next level; nil at the top.
    let nextLevelPounds: Double?
    let nextLevel: StrengthLevel?
}

/// How one exercise did in this session against its history.
struct ExerciseInsight: Identifiable {
    enum Measure { case weight, reps, time }

    let name: String
    let measure: Measure
    /// Best estimated 1RM (lb), best reps, or best seconds, depending on `measure`.
    let best: Double
    /// Same value from the previous session with this exercise; nil on the first time.
    let previousBest: Double?
    /// Total volume (lb x reps, total reps, or total seconds) from the previous session; nil on the first time.
    let previousVolume: Double?
    let sets: Int
    let reps: Int
    let volume: Double
    let isPR: Bool
    /// Sessions that included this exercise in the 30 days up to and including this one.
    let sessionsLast30Days: Int
    let lastDone: Date?
    let standing: LiftStanding?

    var id: String { name }

    /// Progress vs last session: the better of peak strength and total volume. Dropping to a more
    /// controllable weight for more reps or sets still counts as a gain when volume rises.
    var change: Double? {
        var candidates: [Double] = []
        if let previousBest, previousBest > 0 { candidates.append(best / previousBest - 1) }
        if let previousVolume, previousVolume > 0 { candidates.append(volume / previousVolume - 1) }
        return candidates.max()
    }
}

/// Sets landing on one muscle, this session and across the trailing week.
struct MuscleLoad: Identifiable {
    let muscle: Muscle
    let sessionSets: Int
    /// Primary-mover sets in the 7 days up to and including this session.
    let weeklySets: Int
    /// Distinct training days in the trailing 14 days.
    let daysLast14: Int
    let daysSinceLast: Int?

    var id: Muscle { muscle }
}

struct TrainingTotals: Equatable {
    var sessions = 0
    var sets = 0
    var reps = 0
    var volume = 0.0
}

struct WorkoutAssessment {
    /// 0...100.
    let score: Double
    let grade: WeekGrade
    let components: [ScoreComponent]
    let recommendations: [WorkoutRecommendation]
    let exercises: [ExerciseInsight]
    let muscles: [MuscleLoad]
    /// Trailing 7 days including this session, and the 7 days before that.
    let thisWeek: TrainingTotals
    let lastWeek: TrainingTotals
    /// Trailing 28 days including this session.
    let fourWeeks: TrainingTotals
    let usedProfile: Bool
}

// MARK: - Strength standards

/// Approximate bodyweight-ratio standards for the big barbell lifts. These are rules of thumb
/// drawn from commonly published strength tables, not a precise or medical benchmark.
enum StrengthStandards {
    /// Lower bound (× body weight) of novice, intermediate, advanced and elite for a male lifter.
    private static let maleThresholds: [String: [Double]] = [
        "Back Squat": [0.75, 1.25, 1.75, 2.25],
        "Bench Press": [0.5, 1.0, 1.5, 2.0],
        "Deadlift": [1.0, 1.5, 2.0, 2.5],
        "Overhead Press": [0.35, 0.65, 0.9, 1.2],
        "Barbell Row": [0.5, 0.85, 1.2, 1.5],
    ]

    private static let lowerBody: Set<String> = ["Back Squat", "Deadlift"]

    static func isRanked(_ exerciseName: String) -> Bool { maleThresholds[exerciseName] != nil }

    static func standing(exercise: String, e1RM: Double, bodyweight: Double, sex: CalorieCalcSex, age: Int) -> LiftStanding? {
        guard let male = maleThresholds[exercise], bodyweight > 0, e1RM > 0 else { return nil }
        let sexScale = sex == .male ? 1.0 : (lowerBody.contains(exercise) ? 0.8 : 0.65)
        // Strength naturally declines after ~40, so older lifters are held to a lower bar.
        let ageScale = max(0.7, 1 - 0.01 * Double(max(0, age - 40)))
        let thresholds = male.map { $0 * sexScale * ageScale * bodyweight }
        let reached = thresholds.filter { e1RM >= $0 }.count
        let level = StrengthLevel(rawValue: reached) ?? .elite
        let next = StrengthLevel(rawValue: reached + 1)
        return LiftStanding(level: level, nextLevelPounds: next == nil ? nil : thresholds[reached], nextLevel: next)
    }
}

// MARK: - Scorer

/// Scores how effective a strength session was, 0–100, from four inputs:
/// progression versus the last time each lift was done (35%), hard sets per muscle (25%),
/// effort / RPE (20%) and training consistency against the weekly goal (20%). Inputs with no
/// data (no earlier sessions, no RPE logged) are left out and the rest are re-weighted.
/// Deterministic and fully local, like `WeightProgressScorer`.
enum WorkoutScorer {
    static let weights: [String: Double] = ["Progression": 0.35, "Volume": 0.25, "Effort": 0.20, "Consistency": 0.20]
    /// Weekly hard sets per muscle that research associates with steady muscle growth.
    static let weeklySetTarget = 10
    static let weeklySetCeiling = 20
    static let defaultWeeklyGoal = 3
    private static let day: TimeInterval = 86_400

    static func assess(
        session: WorkoutSession,
        history: [WorkoutSession],
        weeklyGoal: Int?,
        profile: TrainingProfile?,
        bodyweight: Double?,
        calendar: Calendar = .current
    ) -> WorkoutAssessment? {
        let sessionSets = (session.sets ?? []).filter { $0.exercise != nil }
        guard !sessionSets.isEmpty else { return nil }

        let end = session.date
        let earlier = history
            .filter { $0 !== session && $0.date < end && !($0.sets ?? []).isEmpty }
            .sorted { $0.date > $1.date }
        let allThrough = [session] + earlier

        let exercises = exerciseInsights(session: session, sets: sessionSets, earlier: earlier,
                                         profile: profile, bodyweight: bodyweight)
        let muscles = muscleLoads(session: session, earlier: earlier, end: end, calendar: calendar)

        // Components
        var components: [ScoreComponent] = []
        components.append(progressionComponent(exercises))
        components.append(volumeComponent(session: session, muscles: muscles))
        components.append(effortComponent(session))
        let goal = (weeklyGoal ?? defaultWeeklyGoal)
        components.append(consistencyComponent(sessions: allThrough, end: end, goal: goal))

        let tracked = components.filter(\.isTracked)
        let totalWeight = tracked.reduce(0) { $0 + (weights[$1.name] ?? 0) }
        let score = totalWeight > 0
            ? tracked.reduce(0) { $0 + $1.progress * (weights[$1.name] ?? 0) } / totalWeight * 100
            : 0

        let recs = recommendations(session: session, exercises: exercises, muscles: muscles,
                                   components: components, earlier: earlier, goal: goal,
                                   profile: profile, calendar: calendar)

        func totals(from: Date, to: Date) -> TrainingTotals {
            var t = TrainingTotals()
            for s in allThrough where s.date > from && s.date <= to {
                t.sessions += 1
                t.sets += (s.sets ?? []).count
                t.reps += (s.sets ?? []).reduce(0) { $0 + $1.reps }
                t.volume += s.totalVolume
            }
            return t
        }

        return WorkoutAssessment(
            score: score,
            grade: WeekGrade(score: score),
            components: components,
            recommendations: recs,
            exercises: exercises,
            muscles: muscles,
            thisWeek: totals(from: end.addingTimeInterval(-7 * day), to: end),
            lastWeek: totals(from: end.addingTimeInterval(-14 * day), to: end.addingTimeInterval(-7 * day)),
            fourWeeks: totals(from: end.addingTimeInterval(-28 * day), to: end),
            usedProfile: profile != nil
        )
    }

    // MARK: Performance math

    /// Epley estimated one-rep max. Reps above 12 are capped since the formula drifts there.
    static func estimatedOneRepMax(weight: Double, reps: Int) -> Double? {
        guard weight > 0, reps > 0 else { return nil }
        if reps == 1 { return weight }
        return weight * (1 + Double(min(reps, 12)) / 30)
    }

    private struct Performance {
        let measure: ExerciseInsight.Measure
        let best: Double
        let volume: Double
        let sets: Int
        let reps: Int
    }

    private static func performance(of sets: [LoggedSet]) -> Performance? {
        guard !sets.isEmpty else { return nil }
        let reps = sets.reduce(0) { $0 + $1.reps }
        if sets.contains(where: { $0.trackingType == .time }) {
            let seconds = sets.map(\.durationSeconds)
            return Performance(measure: .time, best: Double(seconds.max() ?? 0),
                               volume: Double(seconds.reduce(0, +)), sets: sets.count, reps: reps)
        }
        let weighted = sets.compactMap { estimatedOneRepMax(weight: $0.weight, reps: $0.reps) }
        if let best = weighted.max() {
            return Performance(measure: .weight, best: best,
                               volume: sets.reduce(0) { $0 + $1.weight * Double($1.reps) }, sets: sets.count, reps: reps)
        }
        return Performance(measure: .reps, best: Double(sets.map(\.reps).max() ?? 0),
                           volume: Double(reps), sets: sets.count, reps: reps)
    }

    private static func setsByExercise(_ session: WorkoutSession) -> [String: [LoggedSet]] {
        var result: [String: [LoggedSet]] = [:]
        for set in session.sets ?? [] {
            guard let name = set.exercise?.name else { continue }
            result[name, default: []].append(set)
        }
        return result
    }

    // MARK: Insights

    private static func exerciseInsights(
        session: WorkoutSession,
        sets: [LoggedSet],
        earlier: [WorkoutSession],
        profile: TrainingProfile?,
        bodyweight: Double?
    ) -> [ExerciseInsight] {
        var order: [String] = []
        for set in sets.sorted(by: { $0.setNumber < $1.setNumber }) {
            if let name = set.exercise?.name, !order.contains(name) { order.append(name) }
        }
        let current = setsByExercise(session)
        let earlierByExercise = earlier.map { (date: $0.date, sets: setsByExercise($0)) }
        let monthStart = session.date.addingTimeInterval(-30 * day)

        return order.compactMap { name in
            guard let perf = performance(of: current[name] ?? []) else { return nil }
            var previous: Performance?
            var lastDone: Date?
            var sessionsLast30 = 1
            for entry in earlierByExercise {
                guard let theirs = entry.sets[name] else { continue }
                if entry.date > monthStart { sessionsLast30 += 1 }
                if lastDone == nil { lastDone = entry.date }
                if previous == nil, let p = performance(of: theirs), p.measure == perf.measure {
                    previous = p
                }
            }
            var standing: LiftStanding?
            if perf.measure == .weight, StrengthStandards.isRanked(name), let profile {
                let weight = bodyweight ?? profile.weightPounds
                standing = StrengthStandards.standing(exercise: name, e1RM: perf.best, bodyweight: weight,
                                                      sex: profile.sex, age: profile.age)
            }
            return ExerciseInsight(
                name: name, measure: perf.measure, best: perf.best, previousBest: previous?.best, previousVolume: previous?.volume,
                sets: perf.sets, reps: perf.reps, volume: perf.volume,
                isPR: (current[name] ?? []).contains(where: \.isPR),
                sessionsLast30Days: sessionsLast30, lastDone: lastDone, standing: standing
            )
        }
    }

    private static func muscleLoads(session: WorkoutSession, earlier: [WorkoutSession], end: Date, calendar: Calendar) -> [MuscleLoad] {
        let today = MuscleActivation(session: session)
        let weekStart = end.addingTimeInterval(-7 * day)
        let twoWeekStart = end.addingTimeInterval(-14 * day)
        var weekly: [Muscle: Int] = today.primarySets
        var days: [Muscle: Set<Date>] = [:]
        var lastTrained: [Muscle: Date] = [:]
        for muscle in today.primarySets.keys { days[muscle, default: []].insert(calendar.startOfDay(for: end)) }

        for other in earlier {
            let activation = MuscleActivation(session: other)
            for (muscle, count) in activation.primarySets {
                if other.date > weekStart { weekly[muscle, default: 0] += count }
                if other.date > twoWeekStart { days[muscle, default: []].insert(calendar.startOfDay(for: other.date)) }
                if lastTrained[muscle] == nil { lastTrained[muscle] = other.date }
            }
        }

        return today.primarySets.keys
            .map { muscle in
                MuscleLoad(
                    muscle: muscle,
                    sessionSets: today.primarySets[muscle] ?? 0,
                    weeklySets: weekly[muscle] ?? 0,
                    daysLast14: days[muscle]?.count ?? 1,
                    daysSinceLast: lastTrained[muscle].flatMap { calendar.dateComponents([.day], from: calendar.startOfDay(for: $0), to: calendar.startOfDay(for: end)).day }
                )
            }
            .sorted { ($0.sessionSets, $0.muscle.rawValue) > ($1.sessionSets, $1.muscle.rawValue) }
    }

    // MARK: Components

    private static func progressionComponent(_ exercises: [ExerciseInsight]) -> ScoreComponent {
        let comparable = exercises.filter { $0.change != nil || $0.isPR }
        guard !comparable.isEmpty else {
            return ScoreComponent(name: "Progression", progress: 0, detail: "No earlier sessions to compare yet", isTracked: false)
        }
        var up = 0, held = 0, down = 0
        var credit = 0.0
        for exercise in comparable {
            let change = exercise.change ?? 0
            if exercise.isPR || change >= 0.02 { up += 1 } else if change >= -0.03 { held += 1 } else { down += 1 }
            if exercise.isPR {
                credit += 1
            } else if change >= 0.02 {
                credit += 1
            } else if change >= 0 {
                credit += 0.85
            } else if change >= -0.03 {
                credit += 0.7
            } else if change >= -0.10 {
                credit += 0.45
            } else {
                credit += 0.25
            }
        }
        let parts = [up > 0 ? "\(up) up" : nil, held > 0 ? "\(held) held" : nil, down > 0 ? "\(down) down" : nil].compactMap { $0 }
        return ScoreComponent(name: "Progression", progress: credit / Double(comparable.count),
                              detail: parts.joined(separator: " · ") + " vs last time")
    }

    private static func setCredit(_ sets: Int) -> Double {
        switch sets {
        case 0: return 0
        case 1...2: return 0.4
        case 3: return 0.7
        case 4...10: return 1
        case 11...14: return 0.8
        default: return 0.6
        }
    }

    private static func volumeComponent(session: WorkoutSession, muscles: [MuscleLoad]) -> ScoreComponent {
        guard !muscles.isEmpty else {
            return ScoreComponent(name: "Volume", progress: 0, detail: "No muscle-specific sets logged", isTracked: false)
        }
        let credit = muscles.reduce(0) { $0 + setCredit($1.sessionSets) } / Double(muscles.count)
        let average = Double(muscles.reduce(0) { $0 + $1.sessionSets }) / Double(muscles.count)
        return ScoreComponent(name: "Volume", progress: credit,
                              detail: "\(average.formatted(.number.precision(.fractionLength(0...1)))) sets per muscle · 4–10 is the sweet spot")
    }

    private static func effortComponent(_ session: WorkoutSession) -> ScoreComponent {
        guard let rpe = session.averageRPE else {
            return ScoreComponent(name: "Effort", progress: 0, detail: "No RPE rated", isTracked: false)
        }
        let credit: Double
        switch rpe {
        case 7...9: credit = 1
        case 6..<7: credit = 0.7 + 0.3 * (rpe - 6)
        case ..<6: credit = max(0.2, rpe / 6 * 0.7)
        default: credit = max(0.6, 1 - (rpe - 9) * 0.4)
        }
        let label = rpe < 6.5 ? "room to push harder" : rpe > 9.3 ? "near max effort" : "in the productive zone"
        return ScoreComponent(name: "Effort", progress: credit,
                              detail: "RPE \(rpe.formatted(.number.precision(.fractionLength(0...1)))) · \(label)")
    }

    private static func consistencyComponent(sessions: [WorkoutSession], end: Date, goal: Int) -> ScoreComponent {
        guard goal > 0 else {
            return ScoreComponent(name: "Consistency", progress: 0, detail: "No weekly goal set", isTracked: false)
        }
        let count = sessions.filter { $0.date > end.addingTimeInterval(-14 * day) && $0.date <= end }.count
        let target = goal * 2
        return ScoreComponent(name: "Consistency", progress: min(1, Double(count) / Double(target)),
                              detail: "\(count) of \(target) sessions in 14 days (goal \(goal)/week)")
    }

    // MARK: Recommendations

    private static func recommendations(
        session: WorkoutSession,
        exercises: [ExerciseInsight],
        muscles: [MuscleLoad],
        components: [ScoreComponent],
        earlier: [WorkoutSession],
        goal: Int,
        profile: TrainingProfile?,
        calendar: Calendar
    ) -> [WorkoutRecommendation] {
        var wins: [WorkoutRecommendation] = []
        var focus: [WorkoutRecommendation] = []
        var tips: [WorkoutRecommendation] = []

        // Wins
        let prs = exercises.filter(\.isPR).map(\.name)
        if !prs.isEmpty {
            wins.append(.init(kind: .win, title: "New PR: \(prs.prefix(2).joined(separator: ", "))",
                              detail: "Great progress. Repeat the weight next time and aim for one more rep before adding load."))
        }
        let gained = exercises.filter { ($0.change ?? 0) >= 0.02 && !$0.isPR }
        if prs.isEmpty, let best = gained.max(by: { ($0.change ?? 0) < ($1.change ?? 0) }), let change = best.change {
            wins.append(.init(kind: .win, title: "\(best.name) is trending up",
                              detail: "Estimated strength is up \(Int((change * 100).rounded()))% since your last session."))
        }

        // Regressions and plateaus
        if let slipped = exercises.filter({ ($0.change ?? 0) < -0.05 }).min(by: { ($0.change ?? 0) < ($1.change ?? 0) }), let change = slipped.change {
            focus.append(.init(kind: .focus, title: "\(slipped.name) dipped \(Int((-change * 100).rounded()))%",
                               detail: "One off day is normal. If it repeats, check sleep and food, or take a lighter week to recover."))
        }
        let history = [session] + earlier
        if let stalled = exercises.first(where: { isPlateau($0, history: history) }) {
            focus.append(.init(kind: .focus, title: "\(stalled.name) has stalled",
                               detail: "Flat for three sessions. Try one extra rep per set, a small 2.5–5 lb jump, or an extra set."))
        }

        // Effort
        if let rpe = session.averageRPE {
            if rpe < 6.5 {
                focus.append(.init(kind: .focus, title: "Push a little harder",
                                   detail: "Average RPE \(rpe.formatted(.number.precision(.fractionLength(0...1)))). Most growth comes from sets that finish with 1–3 reps left. Try adding weight."))
            } else if rpe > 9.3 {
                focus.append(.init(kind: .focus, title: "Very high effort",
                                   detail: "Nearly everything was near max. Leave 1–2 reps in reserve on most sets, and save all-out sets for the last one."))
            }
        } else {
            tips.append(.init(kind: .tip, title: "Rate your effort",
                              detail: "Adding RPE after each movement makes the effort score and load advice more accurate."))
        }

        // Volume per muscle
        let low = muscles.filter { $0.weeklySets < weeklySetTarget && $0.sessionSets > 0 }
        if let worst = low.min(by: { $0.weeklySets < $1.weeklySets }) {
            focus.append(.init(kind: .focus, title: "\(worst.muscle.displayName): \(worst.weeklySets) sets this week",
                               detail: "Aim for \(weeklySetTarget)–\(weeklySetCeiling) hard sets per muscle each week. Add a session or a couple of sets."))
        }
        if let high = muscles.filter({ $0.weeklySets > weeklySetCeiling + 4 }).max(by: { $0.weeklySets < $1.weeklySets }) {
            focus.append(.init(kind: .focus, title: "\(high.muscle.displayName) volume is high",
                               detail: "\(high.weeklySets) sets in a week is past the point of extra return for most people. Watch recovery."))
        }

        // Frequency: muscles trained last month but not this week
        let worked = Set(muscles.map(\.muscle))
        var lastSeen: [Muscle: Date] = [:]
        var monthCount: [Muscle: Int] = [:]
        for other in earlier where other.date > session.date.addingTimeInterval(-30 * day) {
            for muscle in MuscleActivation(session: other).primarySets.keys {
                monthCount[muscle, default: 0] += 1
                if lastSeen[muscle] == nil { lastSeen[muscle] = other.date }
            }
        }
        let neglected = lastSeen
            .filter { !worked.contains($0.key) && $0.value < session.date.addingTimeInterval(-7 * day) && (monthCount[$0.key] ?? 0) >= 2 }
            .sorted { $0.value < $1.value }
        if let oldest = neglected.first {
            let days = calendar.dateComponents([.day], from: oldest.value, to: session.date).day ?? 7
            tips.append(.init(kind: .tip, title: "Overdue: \(oldest.key.displayName)",
                              detail: "Not trained in \(days) days. Work it into an upcoming session; hitting each muscle about twice a week builds the most."))
        }

        // Recovery
        let recoveryHours: Double = (profile.map { $0.age >= 40 } ?? false) ? 72 : 48
        if let sore = muscles.first(where: { load in
            earlier.contains { other in
                let gap = session.date.timeIntervalSince(other.date) / 3600
                return gap < recoveryHours && gap > 0 && MuscleActivation(session: other).primarySets[load.muscle, default: 0] >= 4 && load.sessionSets >= 4
            }
        }) {
            tips.append(.init(kind: .tip, title: "\(sore.muscle.displayName) needs more rest",
                              detail: "Trained again within \(Int(recoveryHours)) hours. Give each muscle about \(Int(recoveryHours / 24)) days before heavy work."))
        }

        // Consistency
        if let consistency = components.first(where: { $0.name == "Consistency" }), consistency.isTracked, consistency.progress < 0.7 {
            tips.append(.init(kind: .tip, title: "Build consistency",
                              detail: "Hitting your \(goal)-sessions-a-week goal matters more than any single workout."))
        }

        // Strength level
        if let lift = exercises.first(where: { $0.standing?.nextLevelPounds != nil }),
           let standing = lift.standing, let target = standing.nextLevelPounds, let next = standing.nextLevel {
            tips.append(.init(kind: .tip, title: "\(lift.name): \(standing.level.label)",
                              detail: "About a \(Int(target.rounded())) lb estimated max reaches \(next.label). You're at \(Int(lift.best.rounded())) lb."))
        }

        return Array((wins + focus + tips).prefix(5))
    }

    /// Three most recent sessions with the exercise all within 2% of each other (including this one).
    private static func isPlateau(_ exercise: ExerciseInsight, history: [WorkoutSession]) -> Bool {
        var bests: [Double] = []
        for session in history {
            let sets = (session.sets ?? []).filter { $0.exercise?.name == exercise.name }
            guard let perf = performance(of: sets), perf.measure == exercise.measure else { continue }
            bests.append(perf.best)
            if bests.count == 3 { break }
        }
        guard bests.count == 3, let high = bests.max(), let low = bests.min(), low > 0 else { return false }
        return high / low - 1 < 0.02
    }
}
