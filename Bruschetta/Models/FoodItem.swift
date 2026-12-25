import Foundation
import SwiftData

enum FoodSource: String, Codable, CaseIterable {
    case openFoodFacts
    case usda
    case custom
}

enum WeightUnit: String, CaseIterable, Identifiable {
    case grams = "g"
    case ounces = "oz"
    case pounds = "lb"

    var id: String { rawValue }

    var gramsPerUnit: Double {
        switch self {
        case .grams: return 1
        case .ounces: return 28.3495
        case .pounds: return 453.592
        }
    }
}

/// One ingredient of a custom food built from a logged meal. Nutrition is a per-serving
/// snapshot, so the custom food can be re-scaled even if the original food is later changed.
struct FoodComponent: Identifiable, Hashable, Codable {
    var id = UUID()
    var name: String
    var servingDescription: String
    var servingGrams: Double
    /// Number of servings of this ingredient in one serving of the custom food.
    var quantity: Double
    var calories: Double
    var proteinGrams: Double
    var carbsGrams: Double
    var fatGrams: Double
    var sugarGrams: Double
    var fiberGrams: Double
    var sodiumMilligrams: Double

    init(item: FoodItem, quantity: Double) {
        self.name = item.name
        self.servingDescription = item.servingDescription
        self.servingGrams = item.servingSizeGrams
        self.quantity = quantity
        self.calories = item.calories
        self.proteinGrams = item.proteinGrams
        self.carbsGrams = item.carbsGrams
        self.fatGrams = item.fatGrams
        self.sugarGrams = item.sugarGrams
        self.fiberGrams = item.fiberGrams
        self.sodiumMilligrams = item.sodiumMilligrams
    }
}

@Model
final class FoodItem {
    var name: String = ""
    var brand: String?
    var barcode: String?
    var sourceRaw: String = FoodSource.custom.rawValue
    var externalId: String?

    var servingSizeGrams: Double = 100
    var servingDescription: String = "100 g"
    /// JSON-encoded `[ServingOption]`. Use `servingOptions` to read/write.
    private var servingOptionsJSON: String = "[]"
    /// JSON-encoded `[FoodComponent]` for custom foods built from a meal. Empty otherwise.
    private var componentsJSON: String = "[]"
    var calories: Double = 0
    var proteinGrams: Double = 0
    var carbsGrams: Double = 0
    var fatGrams: Double = 0
    var sugarGrams: Double = 0
    var fiberGrams: Double = 0
    var sodiumMilligrams: Double = 0
    /// Official Nutri-Score letter (a–e) from Open Food Facts, when available.
    var nutriScoreRaw: String?
    /// Nutrients the Nutri-Score estimate needs beyond the basic label fields. Optional because
    /// foods saved before these existed (and custom foods) don't carry them.
    var saturatedFatGrams: Double?
    /// Share (0–100) of the food that is fruit, vegetables, legumes or nuts, when the source knows.
    var fruitVegPercent: Double?
    /// Drinks are graded on Nutri-Score's stricter beverage scale, per 100 mL.
    var isBeverage: Bool = false
    /// Contains a non-nutritive sweetener, which adds beverage penalty points.
    var hasSweetener: Bool = false

    var isUserCreated: Bool = false
    /// Starred foods are surfaced first in the meal menu's Quick Add.
    var isFavorite: Bool = false
    var createdAt: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \NutritionEntry.foodItem)
    var entries: [NutritionEntry]? = []

    init(name: String, brand: String? = nil, barcode: String? = nil, source: FoodSource, externalId: String? = nil,
         servingSizeGrams: Double = 100, servingDescription: String = "100 g", servingOptions: [ServingOption] = [],
         calories: Double = 0, proteinGrams: Double = 0, carbsGrams: Double = 0, fatGrams: Double = 0,
         sugarGrams: Double = 0, fiberGrams: Double = 0, sodiumMilligrams: Double = 0,
         isUserCreated: Bool = false) {
        self.name = name
        self.brand = brand
        self.barcode = barcode
        self.sourceRaw = source.rawValue
        self.externalId = externalId
        self.servingSizeGrams = servingSizeGrams
        self.servingDescription = servingDescription
        self.calories = calories
        self.proteinGrams = proteinGrams
        self.carbsGrams = carbsGrams
        self.fatGrams = fatGrams
        self.sugarGrams = sugarGrams
        self.fiberGrams = fiberGrams
        self.sodiumMilligrams = sodiumMilligrams
        self.isUserCreated = isUserCreated
        self.servingOptions = servingOptions.isEmpty
            ? [ServingOption(description: servingDescription, grams: servingSizeGrams)]
            : servingOptions
    }

    var components: [FoodComponent] {
        get {
            guard let data = componentsJSON.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode([FoodComponent].self, from: data) else { return [] }
            return decoded
        }
        set {
            guard let data = try? JSONEncoder().encode(newValue), let json = String(data: data, encoding: .utf8) else { return }
            componentsJSON = json
        }
    }

    var source: FoodSource {
        get { FoodSource(rawValue: sourceRaw) ?? .custom }
        set { sourceRaw = newValue.rawValue }
    }

    /// Alternate ways to log this food (its labeled serving, a flat 100 g reference, etc).
    /// Falls back to a single option built from `servingDescription`/`servingSizeGrams` if
    /// nothing was ever encoded (e.g. items created before this field existed).
    var servingOptions: [ServingOption] {
        get {
            guard let data = servingOptionsJSON.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode([ServingOption].self, from: data),
                  !decoded.isEmpty else {
                return [ServingOption(description: servingDescription, grams: servingSizeGrams)]
            }
            return decoded
        }
        set {
            guard let data = try? JSONEncoder().encode(newValue), let json = String(data: data, encoding: .utf8) else { return }
            servingOptionsJSON = json
        }
    }
}
