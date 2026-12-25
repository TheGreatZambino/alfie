import SwiftUI
import SwiftData

struct RestaurantsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var restaurants: [Restaurant]
    @AppStorage("restaurantSort") private var sort: RestaurantSort = .name
    @State private var search = ""
    @State private var favoritesOnly = false
    @State private var category: RecipeCategory?
    @State private var showAdd = false
    @State private var toDelete: Restaurant?

    private var visible: [Restaurant] {
        Restaurant.filtered(restaurants, search: search, favoritesOnly: favoritesOnly, category: category, sort: sort)
    }

    var body: some View {
        NavigationStack {
            content
        }
    }

    private var content: some View {
        ScrollView {
            if restaurants.isEmpty {
                VStack(spacing: 14) {
                    Image(systemName: "mappin.and.ellipse")
                        .font(.system(size: 34))
                        .foregroundStyle(Color.restaurants)
                    Text("No restaurants yet")
                        .font(.rowTitle)
                        .foregroundStyle(Color.ink)
                    Text("Find places in Apple Maps, rate them and jot down what you ordered.")
                        .font(.rowDetail)
                        .foregroundStyle(Color.inkSecondary)
                        .multilineTextAlignment(.center)
                    Button("Add a restaurant") { showAdd = true }
                        .buttonStyle(.borderedProminent)
                        .tint(.restaurants)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.top, 80)
            } else {
                filterBar
                if visible.isEmpty {
                    ContentUnavailableView("No matching restaurants", systemImage: "magnifyingglass",
                                           description: Text("Try a different search or filter."))
                        .padding(.top, 40)
                }
                LazyVStack(spacing: 10) {
                    ForEach(visible) { place in
                        NavigationLink {
                            RestaurantDetailView(restaurant: place)
                        } label: {
                            RestaurantRow(restaurant: place)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Get directions", systemImage: "arrow.triangle.turn.up.right.diamond") { place.openDirections() }
                            Button(place.isFavorite ? "Remove from favorites" : "Add to favorites",
                                   systemImage: place.isFavorite ? "heart.slash" : "heart") {
                                place.isFavorite.toggle()
                                try? modelContext.save()
                            }
                            Button("Delete", systemImage: "trash", role: .destructive) { toDelete = place }
                        }
                    }
                }
                .padding(20)
            }
        }
        .background(Color.paper)
        .navigationTitle("Restaurants")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search restaurants")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Sort by", selection: $sort) {
                        ForEach(RestaurantSort.allCases) { Text($0.displayName).tag($0) }
                    }
                } label: { Image(systemName: "arrow.up.arrow.down") }
                .accessibilityLabel("Sort restaurants")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Add restaurant")
            }
        }
        .sheet(isPresented: $showAdd) { AddRestaurantView() }
        .confirmationDialog("Delete this restaurant?", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }), titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let place = toDelete {
                    modelContext.delete(place)
                    try? modelContext.save()
                }
                toDelete = nil
            }
        } message: {
            Text("This removes the restaurant and your notes from Alfie Track.")
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                RestaurantFilterChip(title: "Favorites", systemImage: "heart.fill", isOn: favoritesOnly) {
                    favoritesOnly.toggle()
                }
                RestaurantFilterChip(title: "All meals", isOn: category == nil) { category = nil }
                ForEach(RecipeCategory.allCases) { option in
                    RestaurantFilterChip(title: option.displayName, isOn: category == option) {
                        category = category == option ? nil : option
                    }
                }
            }
            .padding(.horizontal, 20)
        }
        .padding(.top, 12)
    }
}

private struct RestaurantFilterChip: View {
    let title: String
    var systemImage: String?
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title)
            }
            .font(.rowDetail)
            .foregroundStyle(isOn ? Color.white : Color.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(isOn ? Color.restaurants : Color.card, in: Capsule())
            .overlay(Capsule().strokeBorder(isOn ? Color.clear : Color.cardBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct RestaurantRow: View {
    let restaurant: Restaurant

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(restaurant.name)
                        .font(.rowTitle)
                        .foregroundStyle(Color.ink)
                        .lineLimit(2)
                    if restaurant.isFavorite {
                        Image(systemName: "heart.fill").font(.system(size: 12)).foregroundStyle(Color.restaurants)
                            .accessibilityLabel("Favorite")
                    }
                }
                if restaurant.rating > 0 { RestaurantStars(rating: restaurant.rating, size: 12) }
                if !restaurant.categories.isEmpty {
                    Text(RecipeCategory.allCases.filter(restaurant.categories.contains).map(\.displayName).joined(separator: " · "))
                        .font(.rowDetail)
                        .foregroundStyle(Color.restaurants)
                }
                if !restaurant.address.isEmpty {
                    Text(restaurant.address)
                        .font(.rowDetail)
                        .foregroundStyle(Color.inkTertiary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            Button {
                restaurant.openDirections()
            } label: {
                Image(systemName: "arrow.triangle.turn.up.right.circle.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(Color.restaurants)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Directions to \(restaurant.name)")
        }
        .cardStyle(radius: 18)
    }
}
