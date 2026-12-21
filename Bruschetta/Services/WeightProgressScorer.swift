import Foundation

struct WeightReading: Equatable {
    let date: Date
    let pounds: Double
    /// True when the reading came from Apple Health.
    var isFromHealth = false
    /// False for Health samples written by other apps, which this app can't remove.
    var canDelete = true

    /// Combines Apple Health and manually logged weights, one reading per calendar day.
    /// Health wins on a day both have, since it is the primary source; manual entries fill the gaps.
    /// Returned oldest first.
    static func merged(health: [WeightReading], local: [WeightReading], calendar: Calendar = .current) -> [WeightReading] {
        var byDay: [Date: WeightReading] = [:]
        for reading in local.sorted(by: { $0.date < $1.date }) {
            byDay[calendar.startOfDay(for: reading.date)] = reading
        }
        for reading in health.sorted(by: { $0.date < $1.date }) {
            byDay[calendar.startOfDay(for: reading.date)] = reading
        }
        return byDay.values.sorted { $0.date < $1.date }
    }
}

struct WeightProgress: Equatable {
    /// 0...100 overall score.
    let score: Double
    let grade: WeekGrade
    let components: [ScoreComponent]
    let summary: PillarSummary
    let currentPounds: Double
    let remainingPounds: Double
    /// Signed lb/week over the trend window (negative = losing). nil with too little data.
    let weeklyRate: Double?
    let reachedGoal: Bool

    /// 0...100 score used by the Overview Nutrition pillar: progress to goal and weigh-in
    /// consistency only (pace is shown on the Weight screen but doesn't affect the pillar).
    var overviewScore: Double {
        guard components.count == 3 else { return score }
        return (components[0].progress * 0.5 + components[2].progress * 0.2) / 0.7 * 100
    }
}

/// Scores weight progress toward a goal weight, 0–100, from three inputs:
/// progress toward the goal (50%), pace of the recent trend (30%), and weigh-in consistency (20%).
/// Pure and deterministic so it's easy to test.
enum WeightProgressScorer {
    static let trendWindowDays = 28
    static let consistencyWindowDays = 14
    /// Weigh-ins per week that earns full consistency credit.
    static let targetWeighInsPerWeek = 2.0
    /// Healthy weekly change band in lb/week.
    static let healthyPace: ClosedRange<Double> = 0.25...2.0
    /// Within this many lb of goal counts as reached.
    static let goalTolerance = 1.0

    static func score(
        readings: [WeightReading],
        startPounds: Double,
        goalPounds: Double,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> WeightProgress? {
        guard startPounds > 0, goalPounds > 0 else { return nil }
        let sorted = readings.sorted { $0.date < $1.date }
        guard let latest = sorted.last else { return nil }

        let current = latest.pounds
        let totalToMove = goalPounds - startPounds   // signed
        let remaining = goalPounds - current          // signed
        // Maintenance goal: start is already at goal, so the aim is to stay put.
        let maintaining = abs(totalToMove) <= goalTolerance
        let reached = maintaining
            ? abs(remaining) <= goalTolerance
            : abs(remaining) <= goalTolerance || sameSide(current, goalPounds, startPounds)

        // 1. Progress toward goal.
        let progressCredit: Double
        let progressDetail: String
        if reached {
            progressCredit = 1
            progressDetail = maintaining ? "Holding at goal weight" : "Goal weight reached"
        } else if maintaining {
            progressCredit = max(0, 1 - (abs(remaining) - goalTolerance) / 5)
            progressDetail = "\(fmt(abs(remaining))) lb off your goal weight"
        } else {
            let moved = (current - startPounds) / totalToMove
            progressCredit = min(max(moved, 0), 1)
            progressDetail = "\(fmt(abs(remaining))) lb to go of \(fmt(abs(totalToMove)))"
        }

        // 2. Pace: linear-regression slope over the trend window.
        let windowStart = calendar.date(byAdding: .day, value: -trendWindowDays, to: now) ?? now
        let windowed = sorted.filter { $0.date >= windowStart }
        let rate = weeklyRate(for: windowed)
        let paceCredit: Double
        let paceDetail: String
        var paceTracked = true
        if reached || maintaining {
            // Maintenance: reward staying put.
            let drift = abs(rate ?? 0)
            paceCredit = rate == nil ? 1 : max(0, 1 - drift / 1.0)
            paceDetail = rate.map { "\(signed($0)) lb/week — hold steady" } ?? "Hold steady"
        } else if let rate {
            let wanted: Double = totalToMove < 0 ? -1 : 1
            let toward = rate * wanted   // positive = moving the right way
            if toward <= 0 {
                paceCredit = 0
                paceDetail = "\(signed(rate)) lb/week — wrong direction"
            } else if toward < healthyPace.lowerBound {
                paceCredit = toward / healthyPace.lowerBound
                paceDetail = "\(signed(rate)) lb/week — a little slow"
            } else if toward <= healthyPace.upperBound {
                paceCredit = 1
                paceDetail = "\(signed(rate)) lb/week — healthy pace"
            } else {
                paceCredit = max(0.5, 1 - (toward - healthyPace.upperBound) / 2)
                paceDetail = "\(signed(rate)) lb/week — faster than recommended"
            }
        } else {
            paceCredit = 0
            paceDetail = "Log a few more weigh-ins"
            paceTracked = false
        }

        // 3. Consistency: weigh-ins in the last two weeks.
        let consistencyStart = calendar.date(byAdding: .day, value: -consistencyWindowDays, to: now) ?? now
        let recentDays = Set(sorted.filter { $0.date >= consistencyStart }.map { calendar.startOfDay(for: $0.date) }).count
        let target = targetWeighInsPerWeek * Double(consistencyWindowDays) / 7
        let consistencyCredit = min(Double(recentDays) / target, 1)
        let consistencyDetail = "\(recentDays) of \(Int(target)) weigh-ins in \(consistencyWindowDays) days"

        let components = [
            ScoreComponent(name: "Progress to goal", progress: progressCredit, detail: progressDetail),
            ScoreComponent(name: "Pace", progress: paceCredit, detail: paceDetail, isTracked: paceTracked),
            ScoreComponent(name: "Consistency", progress: consistencyCredit, detail: consistencyDetail),
        ]

        // Untracked pace (too little data) is excluded and weights renormalize.
        let weights: [Double] = [0.5, 0.3, 0.2]
        var total = 0.0, weightSum = 0.0
        for (c, w) in zip(components, weights) where c.isTracked {
            total += c.progress * w
            weightSum += w
        }
        let score = weightSum > 0 ? total / weightSum * 100 : 0

        return WeightProgress(
            score: score,
            grade: WeekGrade(score: score),
            components: components,
            summary: PillarSummary.make(score: score, components: components.filter(\.isTracked)),
            currentPounds: current,
            remainingPounds: remaining,
            weeklyRate: rate,
            reachedGoal: reached
        )
    }

    /// Least-squares slope in lb/week. Needs ≥2 readings spanning ≥3 days.
    static func weeklyRate(for readings: [WeightReading]) -> Double? {
        guard let first = readings.first, let last = readings.last, readings.count >= 2,
              last.date.timeIntervalSince(first.date) >= 3 * 86_400 else { return nil }
        let t0 = first.date.timeIntervalSinceReferenceDate
        let xs = readings.map { ($0.date.timeIntervalSinceReferenceDate - t0) / 86_400 }
        let ys = readings.map(\.pounds)
        let n = Double(readings.count)
        let mx = xs.reduce(0, +) / n, my = ys.reduce(0, +) / n
        let denom = xs.reduce(0) { $0 + ($1 - mx) * ($1 - mx) }
        guard denom > 0 else { return nil }
        let num = zip(xs, ys).reduce(0) { $0 + ($1.0 - mx) * ($1.1 - my) }
        return num / denom * 7
    }

    /// True when `current` has passed `goal` in the direction of travel from `start`.
    private static func sameSide(_ current: Double, _ goal: Double, _ start: Double) -> Bool {
        start > goal ? current <= goal : current >= goal
    }

    private static func fmt(_ v: Double) -> String { String(format: "%.1f", v) }
    private static func signed(_ v: Double) -> String { String(format: "%+.1f", v) }
}
