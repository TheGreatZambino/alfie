import XCTest
@testable import Bruschetta

@MainActor
final class RecipeFilterTests: XCTestCase {
    private func recipe(_ name: String, age: TimeInterval, favorite: Bool = false,
                        _ categories: Set<RecipeCategory> = []) -> Recipe {
        let recipe = Recipe(name: name)
        recipe.createdAt = Date(timeIntervalSinceNow: -age)
        recipe.isFavorite = favorite
        recipe.categories = categories
        return recipe
    }

    private lazy var all = [
        recipe("waffles", age: 10, [.breakfast]),
        recipe("Apple Pie", age: 30, favorite: true, [.dessert, .snack]),
        recipe("Chili", age: 20, favorite: true, [.dinner])
    ]

    private func names(_ recipes: [Recipe]) -> [String] { recipes.map(\.name) }

    func testSorting() {
        XCTAssertEqual(names(Recipe.filtered(all)), ["Apple Pie", "Chili", "waffles"])
        XCTAssertEqual(names(Recipe.filtered(all, sort: .dateImported)), ["waffles", "Chili", "Apple Pie"])
    }

    func testSearchFavoritesAndCategoryCombine() {
        XCTAssertEqual(names(Recipe.filtered(all, search: " PIE ")), ["Apple Pie"])
        XCTAssertEqual(names(Recipe.filtered(all, favoritesOnly: true)), ["Apple Pie", "Chili"])
        XCTAssertEqual(names(Recipe.filtered(all, category: .snack)), ["Apple Pie"])
        XCTAssertEqual(names(Recipe.filtered(all, search: "waf", favoritesOnly: true)), [])
    }
}
