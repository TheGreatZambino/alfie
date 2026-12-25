import SwiftUI
import SwiftData

/// Fast logging for a single meal: favorites first, then every saved food. Tapping a food
/// logs one serving straight into the meal; the sheet stays open so several can be added.
struct QuickAddFoodView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \FoodItem.name) private var foods: [FoodItem]

    let meal: MealType
    let logDate: Date

    @State private var query = ""
    @State private var editingFood: FoodItem?
    @State private var addedCounts: [PersistentIdentifier: Int] = [:]

    private var filtered: [FoodItem] {
        guard !query.isEmpty else { return foods }
        return foods.filter {
            $0.name.localizedCaseInsensitiveContains(query) || ($0.brand?.localizedCaseInsensitiveContains(query) ?? false)
        }
    }

    private var favorites: [FoodItem] { filtered.filter(\.isFavorite) }
    private var others: [FoodItem] { filtered.filter { !$0.isFavorite } }

    var body: some View {
        NavigationStack {
            List {
                if foods.isEmpty {
                    Text("No saved foods yet. Foods you log, and meals you save as custom foods, show up here.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if !favorites.isEmpty {
                    Section("Favorites") {
                        ForEach(favorites) { row($0) }
                    }
                }
                if !others.isEmpty {
                    Section(favorites.isEmpty ? "Your Foods" : "All Foods") {
                        ForEach(others) { row($0) }
                    }
                }
            }
            .alfiebitListStyle()
            .searchable(text: $query, prompt: "Search your foods")
            .sheet(item: $editingFood) { EditFoodItemView(foodItem: $0) }
            .navigationTitle("Quick Add to \(meal.displayName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func row(_ item: FoodItem) -> some View {
        HStack(spacing: 12) {
            Button {
                add(item)
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name).foregroundStyle(.primary)
                        Text([item.brand, item.servingDescription].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let count = addedCounts[item.persistentModelID] {
                        Text("Added ×\(count)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.food)
                    }
                    Text("\(Int(item.calories).formatted()) cal")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                item.isFavorite.toggle()
                try? modelContext.save()
            } label: {
                Image(systemName: item.isFavorite ? "star.fill" : "star")
                    .foregroundStyle(item.isFavorite ? Color.yellow : Color.secondary)
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(item.isFavorite ? "Remove from favorites" : "Add to favorites")
        }
        .swipeActions(edge: .trailing) {
            Button { editingFood = item } label: { Label("Edit", systemImage: "pencil") }
                .tint(.blue)
        }
        .contextMenu {
            Button { editingFood = item } label: {
                Label(item.components.isEmpty ? "Edit Nutrition Facts" : "Edit Ingredients", systemImage: "pencil")
            }
        }
    }

    private func add(_ item: FoodItem) {
        modelContext.insert(NutritionEntry(date: logDate, mealType: meal, quantity: 1, foodItem: item))
        try? modelContext.save()
        addedCounts[item.persistentModelID, default: 0] += 1
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}
