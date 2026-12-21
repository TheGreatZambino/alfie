import Foundation

/// Per-100g (or per-100mL for drinks) inputs to the Nutri-Score calculation.
struct NutriScoreInput {
    var caloriesPer100g: Double
    var sugarPer100g: Double
    /// Nil when the source doesn't report it; the score then approximates it from total fat.
    var saturatedFatPer100g: Double?
    var fatPer100g: Double
    var sodiumMgPer100g: Double
    var fiberPer100g: Double
    var proteinPer100g: Double
    /// 0–100 share of fruit, vegetables, legumes and nuts. Nil is treated as none.
    var fruitVegPercent: Double?
    var isBeverage: Bool = false
    var hasSweetener: Bool = false
}

/// The 2023 Nutri-Score algorithm for general foods and beverages. Fats/oils/nuts and cheese
/// have their own tweaks in the official spec that aren't modeled here, so those are the
/// foods most likely to land a letter off. Calibrated against Open Food Facts' own scores.
enum NutriScore {
    private static let energyKJ = (1...10).map { Double($0) * 335 }
    private static let energyKJBeverage = (1...10).map { Double($0) * 30 }
    private static let sugars: [Double] = [3.4, 6.8, 10, 14, 17, 20, 24, 27, 31, 34, 37, 41, 44, 48, 51]
    private static let sugarsBeverage = (1...10).map { Double($0) * 1.5 }
    private static let saturatedFat = (1...10).map(Double.init)
    private static let salt = (1...20).map { Double($0) * 0.2 }
    private static let protein: [Double] = [2.4, 4.8, 7.2, 9.6, 12, 14, 17]
    private static let fiber: [Double] = [3.0, 4.1, 5.2, 6.3, 7.4]

    /// Points earned by exceeding each threshold in turn.
    private static func points(_ value: Double, _ thresholds: [Double]) -> Int {
        thresholds.filter { value > $0 }.count
    }

    /// Lower is healthier.
    static func score(_ input: NutriScoreInput) -> Int {
        let kJ = input.caloriesPer100g * 4.184
        let saturated = input.saturatedFatPer100g ?? input.fatPer100g * 0.4
        let saltGrams = input.sodiumMgPer100g * 2.5 / 1000
        let fruitVeg = input.fruitVegPercent ?? 0

        let negative: Int
        let fruitVegPoints: Int
        if input.isBeverage {
            negative = points(kJ, energyKJBeverage) + points(input.sugarPer100g, sugarsBeverage)
                + points(saturated, saturatedFat) + points(saltGrams, salt) + (input.hasSweetener ? 4 : 0)
            fruitVegPoints = fruitVeg > 80 ? 10 : fruitVeg > 60 ? 4 : fruitVeg > 40 ? 2 : 0
        } else {
            negative = points(kJ, energyKJ) + points(input.sugarPer100g, sugars)
                + points(saturated, saturatedFat) + points(saltGrams, salt)
            fruitVegPoints = fruitVeg > 80 ? 5 : fruitVeg > 60 ? 2 : fruitVeg > 40 ? 1 : 0
        }
        // Protein only counts for a food that isn't already heavily penalized, unless it is
        // mostly fruit/veg.
        let proteinPoints = (negative < 11 || fruitVegPoints == 5) ? points(input.proteinPer100g, protein) : 0
        return negative - fruitVegPoints - points(input.fiberPer100g, fiber) - proteinPoints
    }

    static func grade(_ input: NutriScoreInput) -> FoodGrade {
        let score = score(input)
        if input.isBeverage {
            // Official A is water only; no energy, sugar or sweetener is the closest signal we have.
            if input.caloriesPer100g <= 1, input.sugarPer100g <= 0, !input.hasSweetener { return .a }
            switch score {
            case ...2: return .b
            case 3...5: return .c
            case 6...9: return .d
            default: return .e
            }
        }
        switch score {
        case ...0: return .a
        case 1...2: return .b
        case 3...10: return .c
        case 11...18: return .d
        default: return .e
        }
    }
}

/// Best-effort classification from the free-text fields USDA supplies (category, ingredients),
/// since USDA gives no beverage flag, sweetener flag or fruit/veg share.
enum NutriScoreHints {
    static func isBeverage(category: String?, servingUnit: String?) -> Bool {
        let category = (category ?? "").lowercased()
        let dairy = ["yogurt", "cheese", "ice cream", "dessert", "pudding"]
        if dairy.contains(where: category.contains) || category.hasPrefix("milk") { return false }
        let drinks = ["drink", "beverage", "juice", "soda", "water", "tea", "coffee", "smoothie", "kombucha", "plant based milk"]
        if drinks.contains(where: category.contains) { return true }
        return ["ml", "milliliter", "milliliters", "fl oz"].contains((servingUnit ?? "").lowercased()) && category.isEmpty
    }

    static func hasSweetener(ingredients: String?) -> Bool {
        let text = (ingredients ?? "").lowercased()
        return ["aspartame", "sucralose", "acesulfame", "stevia", "steviol", "saccharin", "monk fruit"].contains(where: text.contains)
    }

    private static let produceWords = [
        "tomato", "apple", "banana", "berry", "berries", "orange", "lemon", "lime", "grape", "peach", "pear", "mango",
        "pineapple", "cherry", "cherries", "carrot", "spinach", "kale", "broccoli", "cauliflower", "cabbage", "lettuce",
        "celery", "onion", "garlic", "pepper", "cucumber", "zucchini", "squash", "pumpkin", "potato", "corn", "peas",
        "beans", "lentil", "chickpea", "mushroom", "beet", "avocado", "olive", "vegetable", "fruit", "almond", "peanut",
        "walnut", "cashew", "pecan", "nuts"
    ]
    private static let notProduce = ["oil", "flour", "starch", "syrup", "sugar", "powder", "juice concentrate"]

    /// Splits on commas that aren't inside parentheses, so "tomato puree (water, tomato paste)"
    /// stays one ingredient.
    static func topLevelIngredients(_ text: String) -> [String] {
        var parts: [String] = []
        var current = ""
        var depth = 0
        for character in text {
            switch character {
            case "(", "[": depth += 1
            case ")", "]": depth = max(0, depth - 1)
            default: break
            }
            if character == ",", depth == 0 {
                parts.append(current)
                current = ""
            } else {
                current.append(character)
            }
        }
        parts.append(current)
        return parts.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// Whole produce categories count as ~all fruit/veg. Otherwise the ingredient order is a
    /// rough proxy: labels list by weight, so produce near the front is a large share.
    static func fruitVegPercent(category: String?, ingredients: String?) -> Double {
        let category = (category ?? "").lowercased()
        let processed = ["juice", "drink", "snack", "candy", "dessert", "cookie", "bakery", "pastry", "cake", "chips"]
        if ["vegetable", "fruit", "bean", "legume", "tomato"].contains(where: category.contains),
           !processed.contains(where: category.contains) {
            return 90
        }
        guard let ingredients, !ingredients.isEmpty else { return 0 }
        let shares = [0.65, 0.3, 0.15, 0.07, 0.03]
        let parts = topLevelIngredients(ingredients.lowercased())
        var total = 0.0
        for (index, part) in parts.prefix(shares.count).enumerated() {
            if produceWords.contains(where: part.contains), !notProduce.contains(where: part.contains) {
                total += shares[index]
            }
        }
        return min(100, total * 100)
    }
}
