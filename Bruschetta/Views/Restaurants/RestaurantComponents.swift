import SwiftUI

/// Read-only or tappable 1–5 star rating.
struct RestaurantStars: View {
    let rating: Int
    var size: CGFloat = 14
    var onChange: ((Int) -> Void)?

    var body: some View {
        HStack(spacing: size * 0.25) {
            ForEach(1...5, id: \.self) { star in
                let image = Image(systemName: star <= rating ? "star.fill" : "star")
                    .font(.system(size: size))
                    .foregroundStyle(star <= rating ? Color.restaurants : Color.inkTertiary)
                if let onChange {
                    Button {
                        // Tapping the current rating clears it.
                        onChange(star == rating ? 0 : star)
                    } label: { image.frame(minWidth: 32, minHeight: 32) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(star) star\(star == 1 ? "" : "s")")
                } else {
                    image
                }
            }
        }
        .accessibilityElement(children: onChange == nil ? .ignore : .contain)
        .accessibilityLabel(onChange == nil ? (rating == 0 ? "Not rated" : "\(rating) of 5 stars") : "Rating")
    }
}

/// Multi-select list of meals for a restaurant.
struct RestaurantCategorySection: View {
    @Binding var selection: Set<RecipeCategory>

    var body: some View {
        Section("Meals") {
            ForEach(RecipeCategory.allCases) { category in
                Button {
                    selection.formSymmetricDifference([category])
                } label: {
                    HStack {
                        Text(category.displayName).foregroundStyle(Color.ink)
                        Spacer()
                        if selection.contains(category) { Image(systemName: "checkmark") }
                    }
                }
                .accessibilityAddTraits(selection.contains(category) ? .isSelected : [])
            }
        }
    }
}
