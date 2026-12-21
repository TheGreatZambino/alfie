import Foundation

/// Sex, age, height and weight the user entered in the Nutrition calorie calculator.
/// The calculator has no placeholder defaults, so a profile exists only when every field was
/// actually provided. Workout scoring uses it for strength standards and recovery guidance
/// and skips those parts when it is nil.
struct TrainingProfile: Equatable {
    let sex: CalorieCalcSex
    let age: Int
    let heightInches: Double
    let weightPounds: Double

    static let sexKey = "calorieCalc.sex"
    static let ageKey = "calorieCalc.age"
    static let heightFeetKey = "calorieCalc.heightFeet"
    static let heightInchesKey = "calorieCalc.heightInches"
    static let weightKey = "calorieCalc.weightPounds"

    static func load(_ defaults: UserDefaults = .standard) -> TrainingProfile? {
        guard let sex = (defaults.string(forKey: sexKey)).flatMap(CalorieCalcSex.init(rawValue:)) else { return nil }
        let age = defaults.integer(forKey: ageKey)
        let feet = defaults.integer(forKey: heightFeetKey)
        let weight = defaults.integer(forKey: weightKey)
        guard (13...100).contains(age), feet > 0, weight > 0 else { return nil }
        let inches = defaults.integer(forKey: heightInchesKey)
        return TrainingProfile(sex: sex, age: age, heightInches: Double(feet * 12 + inches), weightPounds: Double(weight))
    }
}
