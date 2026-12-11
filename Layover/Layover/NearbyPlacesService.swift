import Foundation
import MapKit
import CoreLocation
import Observation

struct NearbyPlace: Identifiable {
    let id = UUID()
    let name: String
    let category: NearbyCategory
    let distanceMeters: Double
    let address: String?

    var distanceLabel: String {
        distanceMeters < 1000
            ? "\(Int(distanceMeters)) m"
            : String(format: "%.1f km", distanceMeters / 1000)
    }
}

// Searches real nearby places (pharmacy, ATM, supermarket, mall, store) around a
// fixed coordinate — the hotel — using Apple's own MapKit, no API key or account
// needed. Queries a plain coordinate, not the device's location, so no location
// permission prompt is triggered.
@MainActor
@Observable
final class NearbyPlacesService {
    private(set) var results: [NearbyPlace] = []
    private(set) var isLoading = false
    private(set) var hasSearched = false
    private var latestSearch = UUID()

    func search(categories: Set<NearbyCategory>, around coordinate: CLLocationCoordinate2D) async {
        guard !categories.isEmpty else {
            latestSearch = UUID()
            isLoading = false
            results = []
            hasSearched = false
            return
        }

        let token = UUID()
        latestSearch = token
        isLoading = true
        let origin = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)

        let found = await withTaskGroup(of: [NearbyPlace].self) { group -> [NearbyPlace] in
            for category in categories {
                group.addTask {
                    let items = await Self.lookup(category, around: coordinate)
                    return items.compactMap { item -> NearbyPlace? in
                        guard let name = item.name else { return nil }
                        let itemLocation = CLLocation(
                            latitude: item.placemark.coordinate.latitude,
                            longitude: item.placemark.coordinate.longitude
                        )
                        return NearbyPlace(
                            name: name,
                            category: category,
                            distanceMeters: origin.distance(from: itemLocation),
                            address: item.placemark.thoroughfare
                        )
                    }
                    .sorted { $0.distanceMeters < $1.distanceMeters }
                    .prefix(3)
                    .map { $0 }
                }
            }
            var all: [NearbyPlace] = []
            for await places in group { all.append(contentsOf: places) }
            return all
        }

        // A newer search (e.g. once the location arrives) owns the results now.
        guard token == latestSearch else { return }
        results = found.sorted { $0.distanceMeters < $1.distanceMeters }
        hasSearched = true
        isLoading = false
    }

    /// Apple's point-of-interest lookup searches strictly within a radius of the
    /// coordinate. Categories without a POI type (mall) fall back to a text search.
    nonisolated private static func lookup(_ category: NearbyCategory,
                                           around coordinate: CLLocationCoordinate2D) async -> [MKMapItem] {
        if !category.poiCategories.isEmpty {
            let request = MKLocalPointsOfInterestRequest(center: coordinate, radius: 1500)
            request.pointOfInterestFilter = MKPointOfInterestFilter(including: category.poiCategories)
            if let response = try? await MKLocalSearch(request: request).start(),
               !response.mapItems.isEmpty {
                return response.mapItems
            }
        }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = category.searchTerm
        request.region = MKCoordinateRegion(center: coordinate, latitudinalMeters: 3000, longitudinalMeters: 3000)
        request.resultTypes = .pointOfInterest
        return (try? await MKLocalSearch(request: request).start())?.mapItems ?? []
    }
}

extension NearbyCategory {
    var poiCategories: [MKPointOfInterestCategory] {
        switch self {
        case .eat: [.restaurant]
        case .coffee: [.cafe, .bakery]
        case .sights: [.museum, .park, .nationalPark, .theater]
        case .pharmacy: [.pharmacy]
        case .atm: [.atm]
        case .supermarket: [.foodMarket]
        case .store: [.store]
        case .mall: []
        }
    }
}
