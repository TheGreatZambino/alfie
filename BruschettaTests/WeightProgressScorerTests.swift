import Testing
import Foundation
@testable import Bruschetta

struct WeightProgressScorerTests {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private func day(_ n: Int) -> Date { now.addingTimeInterval(Double(-n) * 86_400) }
    private func r(_ daysAgo: Int, _ lb: Double) -> WeightReading { WeightReading(date: day(daysAgo), pounds: lb) }

    @Test func noGoalOrNoReadingsReturnsNil() {
        #expect(WeightProgressScorer.score(readings: [r(0, 180)], startPounds: 0, goalPounds: 160, now: now) == nil)
        #expect(WeightProgressScorer.score(readings: [], startPounds: 180, goalPounds: 160, now: now) == nil)
    }

    @Test func steadyHealthyLossScoresHigh() {
        // 200 -> 190 over 28 days is ~2.5 lb/week... use 1 lb/week: 4 lb over 28 days.
        let readings = stride(from: 28, through: 0, by: -2).map { r($0, 200 - Double(28 - $0) / 7) }
        let p = WeightProgressScorer.score(readings: readings, startPounds: 200, goalPounds: 180, now: now)!
        #expect(p.weeklyRate! < -0.9 && p.weeklyRate! > -1.1)
        #expect(p.score > 55)
        #expect(!p.reachedGoal)
    }

    @Test func movingWrongWayZeroesPace() {
        let readings = [r(14, 180), r(7, 182), r(0, 184)]
        let p = WeightProgressScorer.score(readings: readings, startPounds: 180, goalPounds: 160, now: now)!
        #expect(p.components[0].progress == 0)
        #expect(p.components[1].progress == 0)
    }

    @Test func reachingGoalGivesFullProgress() {
        let p = WeightProgressScorer.score(readings: [r(7, 165), r(0, 159)], startPounds: 180, goalPounds: 160, now: now)!
        #expect(p.reachedGoal)
        #expect(p.components[0].progress == 1)
    }

    @Test func gainGoalWorks() {
        let p = WeightProgressScorer.score(readings: [r(14, 150), r(0, 155)], startPounds: 150, goalPounds: 160, now: now)!
        #expect(abs(p.components[0].progress - 0.5) < 0.001)
    }

    @Test func tooFewReadingsExcludesPace() {
        let p = WeightProgressScorer.score(readings: [r(0, 175)], startPounds: 180, goalPounds: 160, now: now)!
        #expect(p.weeklyRate == nil)
        #expect(p.components[1].isTracked == false)
    }

    @Test func healthWinsOnSharedDayAndLocalFillsGaps() {
        let health = [WeightReading(date: day(2), pounds: 170, isFromHealth: true)]
        let local = [r(2, 175), r(5, 178)]
        let merged = WeightReading.merged(health: health, local: local)
        #expect(merged.count == 2)
        #expect(merged.first?.pounds == 178)        // oldest first, local gap-filler
        #expect(merged.last?.pounds == 170)         // Health wins on the shared day
        #expect(merged.last?.isFromHealth == true)
    }

    @MainActor
    @Test func overviewBlendsWeightIntoNutritionPillar() {
        let vm = OverviewViewModel()
        let goals = NutritionGoals()
        goals.goalWeightPounds = 160
        goals.startWeightPounds = 180
        let entries = [WeightEntry(date: Date().addingTimeInterval(-14 * 86_400), pounds: 180), WeightEntry(date: Date(), pounds: 170)]
        vm.refresh(sessions: [], workoutGoals: nil, income: nil, bills: [], transactions: [],
                   nutritionEntries: [], nutritionGoal: goals, weightEntries: entries, health: HealthKitManager.shared)
        #expect(vm.weightProgress != nil)
        #expect(vm.nutritionComponents.contains { $0.name == "Weight goal" })
        #expect(vm.calorieScore > 0) // no food logged, so all of it comes from the weight share
    }

    @MainActor
    @Test func turningWeightOffRemovesItFromNutritionPillar() {
        let vm = OverviewViewModel()
        let goals = NutritionGoals()
        goals.goalWeightPounds = 160
        goals.startWeightPounds = 180
        goals.includeWeightInNutrition = false
        let entries = [WeightEntry(date: Date(), pounds: 170)]
        vm.refresh(sessions: [], workoutGoals: nil, income: nil, bills: [], transactions: [],
                   nutritionEntries: [], nutritionGoal: goals, weightEntries: entries, health: HealthKitManager.shared)
        #expect(vm.weightProgress == nil)
        #expect(!vm.nutritionComponents.contains { $0.name == "Weight goal" })
    }
}
