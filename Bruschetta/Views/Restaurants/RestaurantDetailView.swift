import SwiftUI
import SwiftData
import MapKit

struct RestaurantDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let restaurant: Restaurant

    @State private var showEdit = false
    @State private var confirmDelete = false
    @State private var sharePhoto: UIImage?
    @State private var showShare = false
    @State private var preparingShare = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if restaurant.hasCoordinate {
                    Map(initialPosition: .region(MKCoordinateRegion(center: restaurant.coordinate,
                                                                   latitudinalMeters: 1200, longitudinalMeters: 1200)),
                        interactionModes: []) {
                        Marker(restaurant.name, coordinate: restaurant.coordinate).tint(Color.restaurants)
                    }
                    .frame(height: 180)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .allowsHitTesting(false)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(restaurant.name).font(.screenHeadline).foregroundStyle(Color.ink)
                    if !restaurant.address.isEmpty {
                        Text(restaurant.address).font(.subheadline).foregroundStyle(Color.inkSecondary)
                    }
                    RestaurantStars(rating: restaurant.rating, size: 26) { newValue in
                        restaurant.rating = newValue
                        try? modelContext.save()
                    }
                    if !restaurant.categories.isEmpty {
                        Text(RecipeCategory.allCases.filter(restaurant.categories.contains).map(\.displayName).joined(separator: " · "))
                            .font(.rowDetail)
                            .foregroundStyle(Color.restaurants)
                    }
                }

                Button {
                    restaurant.openDirections()
                } label: {
                    Label("Get directions", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                        .font(.rowTitle)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .tint(.restaurants)

                if restaurant.phoneURL != nil || restaurant.websiteURL != nil {
                    HStack(spacing: 12) {
                        if let phone = restaurant.phoneURL {
                            Button { openURL(phone) } label: {
                                Label("Call", systemImage: "phone").frame(maxWidth: .infinity).padding(.vertical, 12)
                            }
                            .buttonStyle(.bordered).tint(.restaurants)
                        }
                        if let site = restaurant.websiteURL {
                            Button { openURL(site) } label: {
                                Label("Website", systemImage: "safari").frame(maxWidth: .infinity).padding(.vertical, 12)
                            }
                            .buttonStyle(.bordered).tint(.restaurants)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("NOTES").sectionLabelStyle()
                        Spacer()
                        Button("Edit") { showEdit = true }
                            .font(.rowDetail)
                            .tint(.restaurants)
                    }
                    if restaurant.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text("No notes yet. Tap Edit to add what you ordered or what to try next time.")
                            .font(.rowDetail).foregroundStyle(Color.inkTertiary)
                    } else {
                        Text(restaurant.notes).foregroundStyle(Color.ink)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardStyle()
            }
            .padding(20)
        }
        .background(Color.paper)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    guard !preparingShare else { return }
                    preparingShare = true
                    Task {
                        sharePhoto = await restaurant.shareSnapshot()
                        preparingShare = false
                        showShare = true
                    }
                } label: {
                    if preparingShare { ProgressView() } else { Image(systemName: "square.and.arrow.up") }
                }
                .accessibilityLabel("Share review")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    restaurant.isFavorite.toggle()
                    try? modelContext.save()
                } label: { Image(systemName: restaurant.isFavorite ? "heart.fill" : "heart") }
                .accessibilityLabel(restaurant.isFavorite ? "Remove from favorites" : "Add to favorites")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Edit", systemImage: "pencil") { showEdit = true }
                    Button("Delete", systemImage: "trash", role: .destructive) { confirmDelete = true }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .sheet(isPresented: $showEdit) { EditRestaurantView(restaurant: restaurant) }
        .sheet(isPresented: $showShare) {
            ShareCardSheet(tint: .restaurants, shareTitle: restaurant.name) {
                RestaurantReviewShareCard(name: restaurant.name, address: restaurant.address,
                                          rating: restaurant.rating, notes: restaurant.notes, photo: sharePhoto)
            }
        }
        .confirmationDialog("Delete this restaurant?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                // Leave the screen first so it never renders a deleted model.
                dismiss()
                let context = modelContext, doomed = restaurant
                Task {
                    try? await Task.sleep(for: .milliseconds(400))
                    context.delete(doomed)
                    try? context.save()
                }
            }
        }
    }
}
