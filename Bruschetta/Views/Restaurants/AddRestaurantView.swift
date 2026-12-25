import SwiftUI
import SwiftData

/// Search Apple Maps and save a place, or add one by hand.
struct AddRestaurantView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @StateObject private var service = RestaurantSearchService()
    @State private var query = ""
    @State private var showManual = false
    @State private var justAdded: Restaurant?

    var body: some View {
        NavigationStack {
            List {
                if service.isSearching {
                    HStack { Spacer(); ProgressView(); Spacer() }
                }
                if let message = service.errorMessage {
                    Text(message).font(.rowDetail).foregroundStyle(Color.inkSecondary)
                }
                ForEach(service.results) { result in
                    Button {
                        let place = result.makeRestaurant()
                        modelContext.insert(place)
                        try? modelContext.save()
                        justAdded = place
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(result.name).font(.rowTitle).foregroundStyle(Color.ink)
                            if !result.address.isEmpty {
                                Text(result.address).font(.rowDetail).foregroundStyle(Color.inkTertiary)
                            }
                        }
                    }
                }
                if service.results.isEmpty && !service.isSearching && query.isEmpty {
                    Text("Search by name, optionally with a city — e.g. “Joe's Pizza New York”.")
                        .font(.rowDetail).foregroundStyle(Color.inkSecondary)
                }
                Section {
                    Button("Add manually", systemImage: "square.and.pencil") { showManual = true }
                }
            }
            .navigationTitle("Add Restaurant")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search Apple Maps")
            .task(id: query) {
                // Debounce keystrokes; .task cancels the previous run when the query changes.
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled else { return }
                await service.search(query)
            }
            .onAppear { service.requestLocation() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .sheet(isPresented: $showManual) {
                EditRestaurantView(restaurant: nil) { dismiss() }
            }
            // After picking a place, go straight to rating / notes / meals.
            .sheet(item: $justAdded, onDismiss: { dismiss() }) { place in
                EditRestaurantView(restaurant: place)
            }
        }
    }
}

/// Create a restaurant by hand, or edit rating, notes, meals and details of a saved one.
struct EditRestaurantView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    let restaurant: Restaurant?
    var onSaved: (() -> Void)?

    @State private var name = ""
    @State private var address = ""
    @State private var phone = ""
    @State private var website = ""
    @State private var notes = ""
    @State private var rating = 0
    @State private var isFavorite = false
    @State private var categories: Set<RecipeCategory> = []
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Details") {
                    TextField("Name", text: $name)
                    TextField("Address", text: $address, axis: .vertical)
                    TextField("Phone", text: $phone).keyboardType(.phonePad)
                    TextField("Website", text: $website)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section("Your rating") {
                    HStack {
                        RestaurantStars(rating: rating, size: 26) { rating = $0 }
                        Spacer()
                        Toggle("Favorite", isOn: $isFavorite).labelsHidden()
                            .accessibilityLabel("Favorite")
                        Image(systemName: isFavorite ? "heart.fill" : "heart").foregroundStyle(Color.restaurants)
                    }
                }
                RestaurantCategorySection(selection: $categories)
                Section("Notes") {
                    TextEditor(text: $notes).frame(minHeight: 120)
                }
            }
            .navigationTitle(restaurant == nil ? "New Restaurant" : "Edit Restaurant")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard !loaded, let restaurant else { return }
        loaded = true
        name = restaurant.name
        address = restaurant.address
        phone = restaurant.phoneNumber
        website = restaurant.websiteURLString
        notes = restaurant.notes
        rating = restaurant.rating
        isFavorite = restaurant.isFavorite
        categories = restaurant.categories
    }

    private func save() {
        let target = restaurant ?? Restaurant(name: "")
        target.name = name.trimmingCharacters(in: .whitespaces)
        target.address = address.trimmingCharacters(in: .whitespacesAndNewlines)
        target.phoneNumber = phone.trimmingCharacters(in: .whitespaces)
        target.websiteURLString = website.trimmingCharacters(in: .whitespaces)
        target.notes = notes
        target.rating = rating
        target.isFavorite = isFavorite
        target.categories = categories
        if restaurant == nil { modelContext.insert(target) }
        try? modelContext.save()
        dismiss()
        onSaved?()
    }
}
