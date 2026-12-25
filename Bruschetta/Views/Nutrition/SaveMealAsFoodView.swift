import SwiftUI
import SwiftData

/// Combines every item in a meal into a single reusable custom `FoodItem`. One serving of
/// the new food equals the whole meal as logged, so adding it later is a single tap.
struct SaveMealAsFoodView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var existingFoods: [FoodItem]

    let meal: MealType
    let entries: [NutritionEntry]

    @State private var name: String
    @State private var markFavorite = true

    init(meal: MealType, entries: [NutritionEntry]) {
        self.meal = meal
        self.entries = entries
        _name = State(initialValue: "")
    }

    private func total(_ keyPath: KeyPath<FoodItem, Double>) -> Double {
        entries.reduce(0) { $0 + (($1.foodItem?[keyPath: keyPath] ?? 0) * $1.quantity) }
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var nameTaken: Bool {
        existingFoods.contains { $0.isUserCreated && $0.name.localizedCaseInsensitiveCompare(trimmedName) == .orderedSame }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("e.g. Usual breakfast", text: $name)
                    if nameTaken {
                        Text("You already have a custom food with this name. Saving will create another.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Includes \(entries.count) item\(entries.count == 1 ? "" : "s")") {
                    ForEach(entries) { entry in
                        HStack {
                            Text(entry.foodItem?.name ?? "Unknown Food")
                            Spacer()
                            Text("\(Int(entry.calories).formatted()) cal")
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Combined Nutrition (1 serving)") {
                    row("Calories", "\(Int(total(\.calories).rounded()).formatted())")
                    row("Protein", "\(Int(total(\.proteinGrams).rounded())) g")
                    row("Carbs", "\(Int(total(\.carbsGrams).rounded())) g")
                    row("Fat", "\(Int(total(\.fatGrams).rounded())) g")
                }

                Section {
                    Toggle("Add to favorites", isOn: $markFavorite)
                }
            }
            .alfiebitListStyle()
            .navigationTitle("Save as Custom Food")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(trimmedName.isEmpty || entries.isEmpty)
                }
            }
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary)
        }
    }

    private func save() {
        guard !trimmedName.isEmpty, !entries.isEmpty else { return }
        let totalGrams = entries.reduce(0) { $0 + (($1.foodItem?.servingSizeGrams ?? 0) * $1.quantity) }
        let food = FoodItem(
            name: trimmedName, source: .custom,
            servingSizeGrams: totalGrams > 0 ? totalGrams : 100,
            servingDescription: "1 serving",
            calories: total(\.calories), proteinGrams: total(\.proteinGrams),
            carbsGrams: total(\.carbsGrams), fatGrams: total(\.fatGrams),
            sugarGrams: total(\.sugarGrams), fiberGrams: total(\.fiberGrams),
            sodiumMilligrams: total(\.sodiumMilligrams), isUserCreated: true
        )
        food.components = entries.compactMap { entry in
            entry.foodItem.map { FoodComponent(item: $0, quantity: entry.quantity) }
        }
        food.isFavorite = markFavorite
        modelContext.insert(food)
        try? modelContext.save()
        dismiss()
    }
}
