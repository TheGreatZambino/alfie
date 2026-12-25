import Testing
import Foundation
@testable import Bruschetta

@MainActor
struct RecoveryScorerTests {
    private let calendar = Calendar.current
    /// A Thursday, so the week has 4 elapsed days.
    private var now: Date { calendar.date(bySettingHour: 18, minute: 0, second: 0, of: RecoveryData.weekStart(for: Date(timeIntervalSinceReferenceDate: 800_000_000)).addingTimeInterval(3 * 86_400 + 3600))! }
    private var weekStart: Date { RecoveryData.weekStart(for: now) }

    private func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: weekStart)! }

    private func inputs(sleep: [Double] = [], sauna: Double = 0, cold: Double = 0, training: [Int] = [], sleepGoal: Double = 8, saunaGoal: Int = 0, coldGoal: Int = 0, rest: Int = 1) -> RecoveryInputs {
        var input = RecoveryInputs(weekStart: weekStart, now: now)
        for (i, hours) in sleep.enumerated() { input.sleepByDay[day(i)] = hours }
        input.saunaMinutesThisWeek = sauna
        input.coldMinutesThisWeek = cold
        input.trainingDays = Set(training.map(day))
        input.sleepGoalHours = sleepGoal
        input.saunaGoalMinutes = saunaGoal
        input.coldGoalMinutes = coldGoal
        input.restDaysGoal = rest
        return input
    }

    @Test func nothingTrackedGivesNoScore() {
        #expect(RecoveryScorer.assess(inputs()).score == nil)
    }

    @Test func sleepOnGoalScoresFull() {
        let result = RecoveryScorer.assess(inputs(sleep: [8, 8.5, 8]))
        #expect(result.score == 100)
    }

    @Test func shortSleepIsPenalized() {
        let result = RecoveryScorer.assess(inputs(sleep: [6, 6, 6]))
        let score = try! #require(result.score)
        #expect(score > 40 && score < 80)
    }

    @Test func untrackedGoalsAreLeftOut() {
        let result = RecoveryScorer.assess(inputs(sleep: [8], sauna: 0, saunaGoal: 0))
        #expect(result.components.filter(\.isTracked).map(\.name) == ["Sleep"])
    }

    @Test func saunaIsPacedToTheWeek() {
        // 4 of 7 days elapsed against a 70 min goal expects 40 min by now.
        let result = RecoveryScorer.assess(inputs(sauna: 40, saunaGoal: 70))
        #expect(result.score == 100)
        let behind = RecoveryScorer.assess(inputs(sauna: 20, saunaGoal: 70))
        #expect(abs((behind.score ?? 0) - 50) < 0.5)
    }

    @Test func restDaysNeedAGapInTraining() {
        let rested = RecoveryScorer.assess(inputs(training: [0, 2], rest: 1))
        #expect(rested.restDaysLast7 >= 1)
        #expect(rested.score == nil)
        let withSleep = RecoveryScorer.assess(inputs(sleep: [8], training: [0, 2], rest: 1))
        #expect(withSleep.score == 100)
        let noRest = RecoveryScorer.assess(inputs(sleep: [8], training: Array(-3...3), rest: 1))
        #expect(noRest.restDaysLast7 == 0)
        #expect(abs((noRest.score ?? 0) - 50.0 / 70.0 * 100) < 0.5)
        #expect(noRest.tips.contains { $0.title == "No rest day this week" })
    }

    @Test func weightsRebalanceAcrossTrackedInputs() {
        // Sleep full (50), sauna zero (15): 50 / 65.
        let result = RecoveryScorer.assess(inputs(sleep: [8, 8], sauna: 0, saunaGoal: 70))
        #expect(abs((result.score ?? 0) - 50.0 / 65.0 * 100) < 0.5)
    }

    @Test func coldAfterLiftingWarns() {
        var input = inputs(sleep: [8])
        let end = now.addingTimeInterval(-3 * 3600)
        input.recentStrength = [DateInterval(start: end.addingTimeInterval(-3600), end: end)]
        input.recentColdPlunges = [end.addingTimeInterval(1800)]
        #expect(RecoveryScorer.assess(input).tips.contains { $0.title == "Cold plunge right after lifting" })
    }

    @Test func healthSleepWinsOverManual() {
        let entry = RecoveryEntry(kind: .sleep, date: day(1), minutes: 300)
        let merged = RecoveryData.sleepByDay(health: [day(1): 7.5], entries: [entry])
        #expect(merged[day(1)] == 7.5)
        let manualOnly = RecoveryData.sleepByDay(health: [:], entries: [entry])
        #expect(manualOnly[day(1)] == 5)
    }

    @Test func readinessFlagsLowHRV() {
        let today = calendar.startOfDay(for: now)
        var hrv: [Date: Double] = [:]
        for i in 3...20 { hrv[today.addingTimeInterval(-Double(i) * 86_400)] = 60 }
        hrv[today] = 45
        #expect(RecoveryScorer.readiness(hrv: hrv, restingHR: [:], today: today) == .strained)
        hrv[today] = 70
        #expect(RecoveryScorer.readiness(hrv: hrv, restingHR: [:], today: today) == .primed)
    }
}
