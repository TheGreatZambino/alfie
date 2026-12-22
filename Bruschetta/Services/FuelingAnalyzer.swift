import Foundation

/// One logged food, reduced to what fueling analysis needs.
struct FuelFood {
    let date: Date
    let meal: MealType
    let calories: Double
    let protein: Double
    let carbs: Double
}

/// One workout, either logged in the app (strength) or read from Apple Health.
struct FuelWorkout {
    let start: Date
    let duration: TimeInterval
    /// Active calories reported by Health; nil when the workout has none.
    let activeCalories: Double?
    /// True for workouts logged in the app, which record no calories of their own.
    let isLoggedInApp: Bool

    var end: Date { start.addingTimeInterval(duration) }
}

enum FuelDayKind: CaseIterable {
    case hard, light, rest

    var label: String {
        switch self {
        case .hard: return "Hard"
        case .light: return "Light"
        case .rest: return "Rest"
        }
    }
}

struct MealIntake {
    var calories = 0.0
    var protein = 0.0
    var carbs = 0.0
}

struct FuelDay: Identifiable {
    let date: Date
    var meals: [MealType: MealIntake] = [:]
    var workoutCount = 0
    var workoutMinutes = 0.0
    var workoutCalories = 0.0
    /// True when any of the workout calories are our estimate rather than a device reading.
    var isBurnEstimated = false
    /// Estimated total burn; nil without the body details needed for resting burn.
    var burn: Double?

    var id: Date { date }
    var calories: Double { meals.values.reduce(0) { $0 + $1.calories } }
    var protein: Double { meals.values.reduce(0) { $0 + $1.protein } }
    var carbs: Double { meals.values.reduce(0) { $0 + $1.carbs } }
    var isEmpty: Bool { meals.isEmpty }
    var isIncomplete: Bool { meals.count < FuelingAnalyzer.completeMealCount || calories < FuelingAnalyzer.completeCalories }
    var kind: FuelDayKind {
        guard workoutCount > 0 else { return .rest }
        return workoutCalories >= FuelingAnalyzer.hardCalories || workoutMinutes >= FuelingAnalyzer.hardMinutes ? .hard : .light
    }
}

struct FuelAverages {
    let days: Int
    let calories: Double
    let protein: Double
    let carbs: Double
    let burn: Double?

    var balance: Double? { burn.map { calories - $0 } }
}

enum WeightDirection {
    case lose, maintain, gain

    /// Daily calories eaten minus burned that counts as on track.
    var balanceRange: ClosedRange<Double> {
        switch self {
        case .lose: return -750 ... -100
        case .maintain: return -250...250
        case .gain: return 100...600
        }
    }

    var label: String {
        switch self {
        case .lose: return "losing weight"
        case .maintain: return "holding your weight"
        case .gain: return "gaining weight"
        }
    }

    static func from(current: Double?, goal: Double, fallback: WeightDirection = .maintain) -> WeightDirection {
        guard let current, goal > 0 else { return fallback }
        if goal < current - WeightProgressScorer.goalTolerance { return .lose }
        if goal > current + WeightProgressScorer.goalTolerance { return .gain }
        return .maintain
    }
}

enum FuelStatus {
    case onTrack, under, over, lowProtein, noWorkouts, noFood, needsDetails

    var headline: String {
        switch self {
        case .onTrack: return "On track"
        case .under: return "Under-fueled"
        case .over: return "Over-fueled"
        case .lowProtein: return "Low protein"
        case .noWorkouts: return "No workouts"
        case .noFood: return "No food yet"
        case .needsDetails: return "Add details"
        }
    }
}

enum DayFuelVerdict {
    case under, proper, over

    var label: String {
        switch self {
        case .under: return "Under-fueled"
        case .proper: return "Properly fueled"
        case .over: return "Over-eating"
        }
    }
}

extension FuelDay {
    /// Intake minus estimated burn (daily living plus every workout that day); nil without burn details.
    var balance: Double? { burn.map { calories - $0 } }

    /// Judged against the same target range as the overall fueling status.
    func verdict(direction: WeightDirection) -> DayFuelVerdict? {
        guard !isEmpty, let balance else { return nil }
        if balance < direction.balanceRange.lowerBound { return .under }
        if balance > direction.balanceRange.upperBound { return .over }
        return .proper
    }
}

struct FuelReport {
    /// Oldest first; finished days only.
    let days: [FuelDay]
    let bodyweight: Double?
    let direction: WeightDirection

    var incompleteDays: Int { days.filter(\.isIncomplete).count }
    var trainingDays: [FuelDay] { days.filter { $0.kind != .rest } }
    func days(of kind: FuelDayKind) -> [FuelDay] { days.filter { $0.kind == kind } }

    func averages(_ subset: [FuelDay]) -> FuelAverages? {
        guard !subset.isEmpty else { return nil }
        let n = Double(subset.count)
        let burns = subset.compactMap(\.burn)
        return FuelAverages(
            days: subset.count,
            calories: subset.reduce(0) { $0 + $1.calories } / n,
            protein: subset.reduce(0) { $0 + $1.protein } / n,
            carbs: subset.reduce(0) { $0 + $1.carbs } / n,
            burn: burns.count == subset.count ? burns.reduce(0, +) / n : nil
        )
    }

    /// Average intake for one meal across `subset`, counting days it wasn't logged as zero.
    func mealAverage(_ meal: MealType, over subset: [FuelDay]) -> MealIntake? {
        guard !subset.isEmpty else { return nil }
        let n = Double(subset.count)
        var total = MealIntake()
        for intake in subset.compactMap({ $0.meals[meal] }) {
            total.calories += intake.calories / n
            total.protein += intake.protein / n
            total.carbs += intake.carbs / n
        }
        return total
    }

    func perPound(_ grams: Double) -> Double? {
        guard let bodyweight, bodyweight > 0 else { return nil }
        return grams / bodyweight
    }

    var training: FuelAverages? { averages(trainingDays) }

    /// Judged on training days, since the question is whether workouts are fueled.
    var status: FuelStatus {
        if days.allSatisfy(\.isEmpty) { return .noFood }
        guard let training else { return .noWorkouts }
        guard let balance = training.balance else { return .needsDetails }
        if balance < direction.balanceRange.lowerBound { return .under }
        if balance > direction.balanceRange.upperBound { return .over }
        if let protein = perPound(training.protein), protein < FuelingAnalyzer.proteinPerPound { return .lowProtein }
        return .onTrack
    }
}

/// Compares what was eaten with what was actually trained. Pure and deterministic so it's easy to test.
enum FuelingAnalyzer {
    static let windowDays = 28
    /// A day with fewer meals or calories than this looks only partly logged.
    static let completeMealCount = 2
    static let completeCalories = 1000.0
    static let hardCalories = 300.0
    static let hardMinutes = 45.0
    /// Grams of protein per pound of body weight that supports recovery from training.
    static let proteinPerPound = 0.7
    /// Resting burn is scaled for everyday movement only; workouts are added separately.
    static let dailyLivingMultiplier = CalorieCalcActivityLevel.sedentary.multiplier
    /// Net MET values (above rest) used when no device recorded calories.
    static let strengthNetMET = 4.0
    static let otherNetMET = 6.0

    /// Mifflin-St Jeor basal metabolic rate.
    static func restingBurn(sex: CalorieCalcSex, age: Int, heightInches: Double, pounds: Double) -> Double {
        let base = 10 * pounds * 0.45359237 + 6.25 * heightInches * 2.54 - 5 * Double(age)
        return sex == .female ? base - 161 : base + 5
    }

    /// The window is the last 28 finished days, starting no earlier than the first food log,
    /// so time before food tracking began isn't counted. Days with nothing logged inside it
    /// stay in and count as zero.
    static func report(
        foods: [FuelFood],
        workouts: [FuelWorkout],
        profile: TrainingProfile?,
        bodyweight: Double?,
        direction: WeightDirection,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> FuelReport {
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day, value: -windowDays, to: today) ?? today
        let firstLog = foods.map(\.date).min().map { calendar.startOfDay(for: $0) } ?? today

        var days: [FuelDay] = []
        var day = max(windowStart, firstLog)
        while day < today {
            days.append(self.day(day, foods: foods, workouts: workouts, profile: profile, bodyweight: bodyweight, calendar: calendar))
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return FuelReport(days: days, bodyweight: bodyweight, direction: direction)
    }

    static func day(
        _ date: Date,
        foods: [FuelFood],
        workouts: [FuelWorkout],
        profile: TrainingProfile?,
        bodyweight: Double?,
        calendar: Calendar = .current
    ) -> FuelDay {
        var result = FuelDay(date: calendar.startOfDay(for: date))
        for food in foods where calendar.isDate(food.date, inSameDayAs: date) {
            var intake = result.meals[food.meal] ?? MealIntake()
            intake.calories += food.calories
            intake.protein += food.protein
            intake.carbs += food.carbs
            result.meals[food.meal] = intake
        }

        let kilograms = (bodyweight ?? 0) * 0.45359237
        let todays = workouts.filter { calendar.isDate($0.start, inSameDayAs: date) }
        let health = todays.filter { !$0.isLoggedInApp }
        // A watch recording that overlaps an app-logged session is the same workout.
        let logged = todays.filter { session in
            session.isLoggedInApp && !health.contains { $0.start < session.end && session.start < $0.end }
        }
        for workout in health + logged {
            result.workoutCount += 1
            result.workoutMinutes += workout.duration / 60
            if let calories = workout.activeCalories, calories > 0 {
                result.workoutCalories += calories
            } else {
                let met = workout.isLoggedInApp ? strengthNetMET : otherNetMET
                result.workoutCalories += met * kilograms * workout.duration / 3600
                result.isBurnEstimated = true
            }
        }

        if let profile, let bodyweight, bodyweight > 0 {
            let resting = restingBurn(sex: profile.sex, age: profile.age, heightInches: profile.heightInches, pounds: bodyweight)
            result.burn = resting * dailyLivingMultiplier + result.workoutCalories
        }
        return result
    }
}
