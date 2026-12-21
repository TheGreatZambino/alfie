import Testing
import Foundation
@testable import Bruschetta

@MainActor
struct FuelingAnalyzerTests {
    private let calendar = Calendar.current
    private var now: Date { calendar.date(bySettingHour: 18, minute: 0, second: 0, of: Date(timeIntervalSinceReferenceDate: 800_000_000))! }
    private let profile = TrainingProfile(sex: .male, age: 30, heightInches: 70, weightPounds: 180)

    private func daysAgo(_ n: Int, hour: Int = 12) -> Date {
        let day = calendar.date(byAdding: .day, value: -n, to: calendar.startOfDay(for: now))!
        return calendar.date(byAdding: .hour, value: hour, to: day)!
    }

    private func food(_ n: Int, _ meal: MealType, _ calories: Double, protein: Double = 70) -> FuelFood {
        FuelFood(date: daysAgo(n), meal: meal, calories: calories, protein: protein, carbs: 100)
    }

    private func report(_ foods: [FuelFood], _ workouts: [FuelWorkout] = [], direction: WeightDirection = .maintain) -> FuelReport {
        FuelingAnalyzer.report(foods: foods, workouts: workouts, profile: profile, bodyweight: 180, direction: direction, now: now)
    }

    private func workout(_ n: Int, minutes: Double = 60, calories: Double? = nil, inApp: Bool = true, hour: Int = 9) -> FuelWorkout {
        FuelWorkout(start: daysAgo(n, hour: hour), duration: minutes * 60, activeCalories: calories, isLoggedInApp: inApp)
    }

    @Test func incompleteAndUnloggedDaysStayInTheAverages() {
        let r = report([food(3, .lunch, 1500), food(3, .dinner, 1500), food(1, .snack, 300)])
        #expect(r.days.count == 3)
        #expect(r.incompleteDays == 2)
        #expect(r.averages(r.days)?.calories == 1100)
    }

    @Test func todayAndTimeBeforeFirstLogAreLeftOut() {
        #expect(report([food(0, .lunch, 900)]).days.isEmpty)
        #expect(report([food(2, .lunch, 900)]).days.count == 2)
    }

    @Test func watchRecordingOfAnAppSessionCountsOnce() {
        let r = report([food(1, .lunch, 900)], [workout(1), workout(1, calories: 350, inApp: false)])
        #expect(r.days[0].workoutCount == 1)
        #expect(r.days[0].workoutCalories == 350)
        #expect(!r.days[0].isBurnEstimated)
        #expect(r.days[0].kind == .hard)
    }

    @Test func strengthSessionWithoutCaloriesIsEstimated() {
        let r = report([food(1, .lunch, 900)], [workout(1, minutes: 30)])
        #expect(r.days[0].isBurnEstimated)
        #expect(abs(r.days[0].workoutCalories - 4 * 180 * 0.45359237 * 0.5) < 0.01)
        #expect(r.days[0].kind == .light)
    }

    @Test func statusFollowsTrainingDayBalanceAndProtein() {
        let workouts = [workout(1, calories: 400, inApp: false)]
        // Burn is about 1.2 × 1783 + 400 ≈ 2540.
        #expect(report([food(1, .lunch, 700), food(1, .dinner, 700)], workouts).status == .under)
        #expect(report([food(1, .lunch, 1250), food(1, .dinner, 1250)], workouts).status == .onTrack)
        #expect(report([food(1, .lunch, 1250, protein: 30), food(1, .dinner, 1250, protein: 30)], workouts).status == .lowProtein)
        #expect(report([food(1, .lunch, 2000), food(1, .dinner, 2000)], workouts).status == .over)
        // The same moderate deficit is on track when losing weight.
        #expect(report([food(1, .lunch, 1100), food(1, .dinner, 1100)], workouts, direction: .lose).status == .onTrack)
        #expect(report([food(1, .lunch, 1100), food(1, .dinner, 1100)], workouts).status == .under)
    }

    @Test func mealAveragesCountMissedMealsAsZero() {
        let r = report([food(2, .breakfast, 600), food(1, .lunch, 800)])
        #expect(r.mealAverage(.breakfast, over: r.days)?.calories == 300)
    }

    @Test func weightDirectionFollowsGoal() {
        #expect(WeightDirection.from(current: 180, goal: 170) == .lose)
        #expect(WeightDirection.from(current: 180, goal: 190) == .gain)
        #expect(WeightDirection.from(current: 180, goal: 180.5) == .maintain)
        #expect(WeightDirection.from(current: 180, goal: 0, fallback: .lose) == .lose)
    }
}
