import Testing
@testable import Bruschetta

struct RestaurantTests {
    private func make(_ name: String, rating: Int = 0, favorite: Bool = false, meals: Set<RecipeCategory> = []) -> Restaurant {
        let r = Restaurant(name: name, address: "1 Main St, Springfield")
        r.rating = rating
        r.isFavorite = favorite
        r.categories = meals
        return r
    }

    @Test func categoriesRoundTrip() {
        let r = make("Diner", meals: [.lunch, .breakfast])
        #expect(r.categoriesRaw == "breakfast,lunch")
        #expect(r.categories == [.breakfast, .lunch])
    }

    @Test func filtersByMealFavoriteAndSearch() {
        let all = [make("Brunch Spot", rating: 4, favorite: true, meals: [.breakfast]),
                   make("Taco Place", rating: 5, meals: [.lunch, .dinner]),
                   make("Pizzeria", rating: 3, meals: [.dinner])]
        #expect(Restaurant.filtered(all, category: .dinner).map(\.name) == ["Pizzeria", "Taco Place"])
        #expect(Restaurant.filtered(all, favoritesOnly: true).map(\.name) == ["Brunch Spot"])
        #expect(Restaurant.filtered(all, search: "taco").map(\.name) == ["Taco Place"])
        #expect(Restaurant.filtered(all, search: "springfield").count == 3)
    }

    @Test func sortsByRating() {
        let all = [make("A", rating: 2), make("B", rating: 5), make("C", rating: 5)]
        #expect(Restaurant.filtered(all, sort: .rating).map(\.name) == ["B", "C", "A"])
    }

    @Test func restaurantsTabIsLastAndNotPinnedByDefault() {
        let modules: Set<TrackedModule> = [.finance, .restaurants]
        #expect(TabLayout.entries(modules: modules) == [.finance, .restaurants])
        #expect(TabLayout.pinned(stored: "", modules: modules) == [.finance])
        #expect(TabLayout.pinned(stored: "", modules: [.restaurants]) == [.restaurants])
        #expect(TrackedModule.restaurants.tab == .restaurants)
    }
}
