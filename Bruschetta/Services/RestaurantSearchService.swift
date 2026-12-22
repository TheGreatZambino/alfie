import Foundation
import Combine
import MapKit
import CoreLocation

/// A search hit from Apple Maps.
struct RestaurantSearchResult: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let address: String
    let latitude: Double
    let longitude: Double
    let phoneNumber: String
    let websiteURLString: String

    func makeRestaurant() -> Restaurant {
        Restaurant(name: name, address: address, latitude: latitude, longitude: longitude,
                   phoneNumber: phoneNumber, websiteURLString: websiteURLString)
    }
}

/// Searches Apple Maps for restaurants. Results are biased toward the user's location when
/// permission is granted; search still works without it.
@MainActor
final class RestaurantSearchService: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var results: [RestaurantSearchResult] = []
    @Published var isSearching = false
    @Published var errorMessage: String?

    private let manager = CLLocationManager()
    private var location: CLLocation?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func requestLocation() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
        default: break
        }
    }

    func search(_ query: String) async {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { results = []; errorMessage = nil; return }
        isSearching = true
        defer { isSearching = false }

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = trimmed
        request.resultTypes = .pointOfInterest
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.restaurant, .cafe, .bakery, .brewery, .winery, .foodMarket])
        if let location {
            request.region = MKCoordinateRegion(center: location.coordinate,
                                                latitudinalMeters: 40_000, longitudinalMeters: 40_000)
        }
        do {
            let response = try await MKLocalSearch(request: request).start()
            if Task.isCancelled { return }
            results = response.mapItems.map(Self.result(from:))
            errorMessage = results.isEmpty ? "No restaurants found. Try adding a city." : nil
        } catch {
            if Task.isCancelled { return }
            results = []
            errorMessage = "Couldn't search Apple Maps. Check your connection and try again."
        }
    }

    private static func result(from item: MKMapItem) -> RestaurantSearchResult {
        let placemark = item.placemark
        let street = [placemark.subThoroughfare, placemark.thoroughfare].compactMap { $0 }.joined(separator: " ")
        let address = [street, placemark.locality, placemark.administrativeArea]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
        return RestaurantSearchResult(
            name: item.name ?? "Restaurant",
            address: address,
            latitude: placemark.coordinate.latitude,
            longitude: placemark.coordinate.longitude,
            phoneNumber: item.phoneNumber ?? "",
            websiteURLString: item.url?.absoluteString ?? ""
        )
    }

    // MARK: CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways {
            manager.requestLocation()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        Task { @MainActor in self.location = latest }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}
