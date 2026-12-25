import SwiftUI
import SwiftData

/// Edits a `FoodItem` in place. Every `NutritionEntry` referencing this item computes its
/// macros live from the item's stored values, so a correction here fixes both past and
/// future logs of the same food — no need to re-correct it each time it's eaten again.
struct EditFoodItemView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let foodItem: FoodItem

    @State private var name: String
    @State private var servingDescription: String
    @State private var servingSizeGramsText: String
    @State private var caloriesText: String
    @State private var proteinText: String
    @State private var carbsText: String
    @State private var fatText: String
    @State private var sugarText: String
    @State private var fiberText: String
    @State private var sodiumText: String
    @State private var showMoreNutrients = false
    @State private var components: [FoodComponent]
    @State private var quantityTexts: [UUID: String]

    private var hasComponents: Bool { !components.isEmpty }

    private func componentTotal(_ keyPath: KeyPath<FoodComponent, Double>) -> Double {
        components.reduce(0) { $0 + $1[keyPath: keyPath] * $1.quantity }
    }

    init(foodItem: FoodItem) {
        self.foodItem = foodItem
        let parts = foodItem.components
        _components = State(initialValue: parts)
        _quantityTexts = State(initialValue: Dictionary(uniqueKeysWithValues: parts.map { ($0.id, Self.format($0.quantity)) }))
        _name = State(initialValue: foodItem.name)
        _servingDescription = State(initialValue: foodItem.servingDescription)
        _servingSizeGramsText = State(initialValue: Self.format(foodItem.servingSizeGrams))
        _caloriesText = State(initialValue: Self.format(foodItem.calories))
        _proteinText = State(initialValue: Self.format(foodItem.proteinGrams))
        _carbsText = State(initialValue: Self.format(foodItem.carbsGrams))
        _fatText = State(initialValue: Self.format(foodItem.fatGrams))
        _sugarText = State(initialValue: Self.format(foodItem.sugarGrams))
        _fiberText = State(initialValue: Self.format(foodItem.fiberGrams))
        _sodiumText = State(initialValue: Self.format(foodItem.sodiumMilligrams))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Food") {
                    TextField("Name", text: $name)
                    HStack {
                        Text("Serving")
                        Spacer()
                        TextField("e.g. 100 g", text: $servingDescription)
                            .multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("Serving size (g)")
                        Spacer()
                        TextField("100", text: $servingSizeGramsText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                    }
                }

                if hasComponents {
                    Section {
                        ForEach(components) { component in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(component.name)
                                HStack {
                                    Text("Servings of \(component.servingDescription)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    TextField("1", text: quantityBinding(component.id))
                                        .keyboardType(.decimalPad)
                                        .multilineTextAlignment(.trailing)
                                        .frame(width: 70)
                                }
                                Text("\(Int((component.calories * component.quantity).rounded())) cal")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .onDelete { offsets in
                            components.remove(atOffsets: offsets)
                        }
                    } header: {
                        Text("Ingredients")
                    } footer: {
                        Text("Change the amount of each item, or swipe to remove it. Totals update automatically.")
                    }

                    Section("Combined Nutrition (1 serving)") {
                        summaryRow("Calories", Int(componentTotal(\.calories).rounded()).formatted())
                        summaryRow("Protein", "\(Int(componentTotal(\.proteinGrams).rounded())) g")
                        summaryRow("Carbs", "\(Int(componentTotal(\.carbsGrams).rounded())) g")
                        summaryRow("Fat", "\(Int(componentTotal(\.fatGrams).rounded())) g")
                    }
                } else {
                    Section("Nutrition per Serving") {
                        numberField("Calories", text: $caloriesText)
                        numberField("Protein (g)", text: $proteinText)
                        numberField("Carbs (g)", text: $carbsText)
                        numberField("Fat (g)", text: $fatText)
                    }

                    DisclosureGroup("More", isExpanded: $showMoreNutrients) {
                        numberField("Sugar (g)", text: $sugarText)
                        numberField("Fiber (g)", text: $fiberText)
                        numberField("Sodium (mg)", text: $sodiumText)
                    }
                }

                Section {
                    Text("This updates \"\(foodItem.name)\" everywhere it's logged, including past entries, so you won't need to fix it again next time.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .alfiebitListStyle()
            .navigationTitle("Edit Food")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || (!foodItem.components.isEmpty && components.isEmpty))
                }
            }
        }
    }

    private func quantityBinding(_ id: UUID) -> Binding<String> {
        Binding(
            get: { quantityTexts[id] ?? "" },
            set: { text in
                quantityTexts[id] = text
                if let value = Double(text), value > 0, let index = components.firstIndex(where: { $0.id == id }) {
                    components[index].quantity = value
                }
            }
        )
    }

    private func summaryRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary)
        }
    }

    private func numberField(_ title: String, text: Binding<String>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 80)
        }
    }

    private static func format(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(value)) : String(value)
    }

    private func save() {
        foodItem.name = name.trimmingCharacters(in: .whitespaces)
        let oldBaseOption = foodItem.servingOptions.first
        foodItem.servingDescription = servingDescription
        let servingSizeGrams = Double(servingSizeGramsText) ?? foodItem.servingSizeGrams
        foodItem.servingSizeGrams = servingSizeGrams > 0 ? servingSizeGrams : 100
        // Keep the base serving option (used for weight/serving-count conversions) in sync
        // with the manually edited description/size; any other alternate options (e.g. a
        // flat "100 g") stay untouched since they remain valid regardless.
        var options = foodItem.servingOptions
        if let oldBaseOption, let index = options.firstIndex(where: { $0.id == oldBaseOption.id }) {
            options[index] = ServingOption(description: foodItem.servingDescription, grams: foodItem.servingSizeGrams)
        } else {
            options = [ServingOption(description: foodItem.servingDescription, grams: foodItem.servingSizeGrams)]
        }
        foodItem.servingOptions = options
        if hasComponents {
            foodItem.components = components
            foodItem.calories = componentTotal(\.calories)
            foodItem.proteinGrams = componentTotal(\.proteinGrams)
            foodItem.carbsGrams = componentTotal(\.carbsGrams)
            foodItem.fatGrams = componentTotal(\.fatGrams)
            foodItem.sugarGrams = componentTotal(\.sugarGrams)
            foodItem.fiberGrams = componentTotal(\.fiberGrams)
            foodItem.sodiumMilligrams = componentTotal(\.sodiumMilligrams)
            let grams = components.reduce(0) { $0 + $1.servingGrams * $1.quantity }
            if grams > 0 {
                foodItem.servingSizeGrams = grams
                var options = foodItem.servingOptions
                if !options.isEmpty {
                    options[0] = ServingOption(description: foodItem.servingDescription, grams: grams)
                    foodItem.servingOptions = options
                }
            }
        } else {
            foodItem.calories = Double(caloriesText) ?? 0
            foodItem.proteinGrams = Double(proteinText) ?? 0
            foodItem.carbsGrams = Double(carbsText) ?? 0
            foodItem.fatGrams = Double(fatText) ?? 0
            foodItem.sugarGrams = Double(sugarText) ?? 0
            foodItem.fiberGrams = Double(fiberText) ?? 0
            foodItem.sodiumMilligrams = Double(sodiumText) ?? 0
        }
        try? modelContext.save()
        dismiss()
    }
}
