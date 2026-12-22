import Foundation
import SwiftData
import CoreLocation
import MapKit

enum RestaurantSort: String, CaseIterable, Identifiable {
    case name, rating, dateAdded

    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .name: return "Name (A–Z)"
        case .rating: return "Rating (highest)"
        case .dateAdded: return "Date added (newest)"
        }
    }
}

/// A place to eat, saved from Apple Maps, with a personal 1–5 star rating, notes and meal categories.
/// Meals reuse `RecipeCategory` so restaurants and recipes are categorized the same way.
@Model
final class Restaurant {
    var name: String = ""
    var address: String = ""
    var latitude: Double = 0
    var longitude: Double = 0
    var phoneNumber: String = ""
    var websiteURLString: String = ""
    var notes: String = ""
    /// 0 = not yet rated, otherwise 1...5.
    var rating: Int = 0
    var isFavorite: Bool = false
    var createdAt: Date = Date()
    /// Comma-separated `RecipeCategory` raw values. A restaurant can belong to several.
    var categoriesRaw: String = ""

    init(name: String, address: String = "", latitude: Double = 0, longitude: Double = 0,
         phoneNumber: String = "", websiteURLString: String = "") {
        self.name = name
        self.address = address
        self.latitude = latitude
        self.longitude = longitude
        self.phoneNumber = phoneNumber
        self.websiteURLString = websiteURLString
    }

    var categories: Set<RecipeCategory> {
        get { Set(categoriesRaw.split(separator: ",").compactMap { RecipeCategory(rawValue: String($0)) }) }
        set { categoriesRaw = RecipeCategory.allCases.filter(newValue.contains).map(\.rawValue).joined(separator: ",") }
    }

    var hasCoordinate: Bool { latitude != 0 || longitude != 0 }
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
    var websiteURL: URL? { URL(string: websiteURLString).flatMap { $0.scheme != nil ? $0 : nil } }
    var phoneURL: URL? {
        let digits = phoneNumber.filter { $0.isNumber || $0 == "+" }
        return digits.isEmpty ? nil : URL(string: "tel:\(digits)")
    }

    /// The Apple Maps item for this place, used for directions.
    var mapItem: MKMapItem {
        let item: MKMapItem
        if hasCoordinate {
            item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        } else {
            item = MKMapItem()
        }
        item.name = name
        item.phoneNumber = phoneNumber.isEmpty ? nil : phoneNumber
        item.url = websiteURL
        return item
    }

    /// Opens Apple Maps with driving directions. Falls back to a Maps search when the place has no coordinate.
    func openDirections() {
        if hasCoordinate {
            mapItem.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
        } else {
            let query = [name, address].filter { !$0.isEmpty }.joined(separator: " ")
            guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                  let url = URL(string: "http://maps.apple.com/?daddr=\(encoded)") else { return }
            UIApplication.shared.open(url)
        }
    }

    /// A picture of this place from Apple Maps for share cards: the Look Around street-level photo when Apple has
    /// one, otherwise a map snapshot with a pin. Nil when the place has no coordinate or both lookups fail.
    @MainActor
    func shareSnapshot(size: CGSize = CGSize(width: 304, height: 210)) async -> UIImage? {
        guard hasCoordinate else { return nil }
        let coordinate = self.coordinate

        if let scene = try? await MKLookAroundSceneRequest(coordinate: coordinate).scene {
            let options = MKLookAroundSnapshotter.Options()
            options.size = size
            if let snapshot = try? await MKLookAroundSnapshotter(scene: scene, options: options).snapshot {
                return snapshot.image
            }
        }

        let options = MKMapSnapshotter.Options()
        options.region = MKCoordinateRegion(center: coordinate, latitudinalMeters: 500, longitudinalMeters: 500)
        options.size = size
        options.scale = 3
        guard let snapshot = try? await MKMapSnapshotter(options: options).start() else { return nil }
        let point = snapshot.point(for: coordinate)
        return UIGraphicsImageRenderer(size: size).image { _ in
            snapshot.image.draw(at: .zero)
            let pin = UIImage(systemName: "mappin.circle.fill",
                              withConfiguration: UIImage.SymbolConfiguration(pointSize: 40, weight: .bold))?
                .withTintColor(.systemRed, renderingMode: .alwaysOriginal)
            if let pin {
                pin.draw(at: CGPoint(x: point.x - pin.size.width / 2, y: point.y - pin.size.height / 2))
            }
        }
    }

    /// The restaurants matching every active filter, in the requested order.
    static func filtered(_ restaurants: [Restaurant], search: String = "", favoritesOnly: Bool = false,
                         category: RecipeCategory? = nil, sort: RestaurantSort = .name) -> [Restaurant] {
        let query = search.trimmingCharacters(in: .whitespaces)
        return restaurants
            .filter { place in
                (!favoritesOnly || place.isFavorite)
                    && (category.map { place.categories.contains($0) } ?? true)
                    && (query.isEmpty || place.name.localizedStandardContains(query)
                        || place.address.localizedStandardContains(query))
            }
            .sorted { a, b in
                switch sort {
                case .name: return a.name.localizedStandardCompare(b.name) == .orderedAscending
                case .rating:
                    return a.rating != b.rating ? a.rating > b.rating
                        : a.name.localizedStandardCompare(b.name) == .orderedAscending
                case .dateAdded: return a.createdAt > b.createdAt
                }
            }
    }
}
