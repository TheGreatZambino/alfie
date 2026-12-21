import Testing
import Foundation
import SwiftData
@testable import Bruschetta

@MainActor
struct WorkoutScorerTests {
    private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
    private func day(_ n: Int) -> Date { now.addingTimeInterval(Double(-n) * 86_400) }

    private func context() throws -> ModelContext {
        let schema = Schema(AppSchema.models)
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return ModelContext(try ModelContainer(for: schema, configurations: [config]))
    }

    private func session(_ ctx: ModelContext, daysAgo: Int, exercise: Exercise, weight: Double, reps: Int, sets: Int = 4, rpe: Int = 0, pr: Bool = false) -> WorkoutSession {
        let s = WorkoutSession(date: day(daysAgo), name: "Test")
        ctx.insert(s)
        for i in 1...sets {
            let set = LoggedSet(exercise: exercise, setNumber: i, weight: weight, reps: reps)
            set.rpe = rpe
            set.isPR = pr
            ctx.insert(set)
            set.session = s
        }
        return s
    }

    @Test func emptySessionReturnsNil() throws {
        let ctx = try context()
        let s = WorkoutSession(name: "Empty")
        ctx.insert(s)
        #expect(WorkoutScorer.assess(session: s, history: [], weeklyGoal: 3, profile: nil, bodyweight: nil) == nil)
    }

    @Test func epleyEstimate() {
        #expect(WorkoutScorer.estimatedOneRepMax(weight: 100, reps: 1) == 100)
        #expect(abs(WorkoutScorer.estimatedOneRepMax(weight: 100, reps: 10)! - 133.33) < 0.1)
        #expect(WorkoutScorer.estimatedOneRepMax(weight: 0, reps: 10) == nil)
    }

    @Test func firstSessionSkipsProgressionAndReweights() throws {
        let ctx = try context()
        let bench = Exercise(name: "Bench Press", muscleGroup: .chest)
        ctx.insert(bench)
        let s = session(ctx, daysAgo: 0, exercise: bench, weight: 135, reps: 8, rpe: 8)
        let result = try #require(WorkoutScorer.assess(session: s, history: [s], weeklyGoal: 3, profile: nil, bodyweight: nil))
        #expect(result.components.first { $0.name == "Progression" }?.isTracked == false)
        #expect(result.score > 0 && result.score <= 100)
    }

    @Test func improvingLiftScoresHigherThanRegressing() throws {
        let ctx = try context()
        let bench = Exercise(name: "Bench Press", muscleGroup: .chest)
        ctx.insert(bench)
        let before = session(ctx, daysAgo: 4, exercise: bench, weight: 135, reps: 8, rpe: 8)
        let better = session(ctx, daysAgo: 0, exercise: bench, weight: 145, reps: 8, rpe: 8)
        let worse = session(ctx, daysAgo: 0, exercise: bench, weight: 115, reps: 8, rpe: 8)
        let up = try #require(WorkoutScorer.assess(session: better, history: [before, better], weeklyGoal: 3, profile: nil, bodyweight: nil))
        let down = try #require(WorkoutScorer.assess(session: worse, history: [before, worse], weeklyGoal: 3, profile: nil, bodyweight: nil))
        #expect(up.score > down.score)
        #expect((up.exercises.first?.change ?? 0) > 0)
    }

    @Test func lowEffortFlagged() throws {
        let ctx = try context()
        let bench = Exercise(name: "Bench Press", muscleGroup: .chest)
        ctx.insert(bench)
        let s = session(ctx, daysAgo: 0, exercise: bench, weight: 95, reps: 10, rpe: 4)
        let result = try #require(WorkoutScorer.assess(session: s, history: [s], weeklyGoal: 3, profile: nil, bodyweight: nil))
        #expect(result.recommendations.contains { $0.title == "Push a little harder" })
    }

    @Test func strengthStandardsNeedProfile() {
        #expect(StrengthStandards.standing(exercise: "Bench Press", e1RM: 225, bodyweight: 180, sex: .male, age: 30)?.level == .intermediate)
        #expect(StrengthStandards.standing(exercise: "Bench Press", e1RM: 100, bodyweight: 180, sex: .male, age: 30)?.level == .novice)
        #expect(StrengthStandards.standing(exercise: "Bench Press", e1RM: 80, bodyweight: 180, sex: .male, age: 30)?.level == .beginner)
        #expect(StrengthStandards.standing(exercise: "Leg Press", e1RM: 500, bodyweight: 180, sex: .male, age: 30) == nil)
        let female = StrengthStandards.standing(exercise: "Bench Press", e1RM: 120, bodyweight: 150, sex: .female, age: 30)
        let male = StrengthStandards.standing(exercise: "Bench Press", e1RM: 120, bodyweight: 150, sex: .male, age: 30)
        #expect(female!.level > male!.level)
    }

    @Test func profileRequiresEveryField() throws {
        let defaults = try #require(UserDefaults(suiteName: "TrainingProfileTests"))
        defaults.removePersistentDomain(forName: "TrainingProfileTests")
        #expect(TrainingProfile.load(defaults) == nil)
        defaults.set("Female", forKey: TrainingProfile.sexKey)
        defaults.set(34, forKey: TrainingProfile.ageKey)
        defaults.set(5, forKey: TrainingProfile.heightFeetKey)
        #expect(TrainingProfile.load(defaults) == nil)
        defaults.set(140, forKey: TrainingProfile.weightKey)
        let profile = try #require(TrainingProfile.load(defaults))
        #expect(profile.sex == .female && profile.age == 34 && profile.heightInches == 60)
    }
}
