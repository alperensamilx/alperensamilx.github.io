import MapKit

/// Finds a place the user typed in the Atlas with Apple Maps (free, no key)
/// and works out which country shape on the map it falls in.
enum PlaceLookup {
    static func locate(_ place: CustomPlace) async -> CustomPlace {
        var result = place
        var queries: [String] = []
        let area = [place.city, place.country].filter { !$0.isEmpty }.joined(separator: ", ")
        if !place.code.isEmpty { queries.append("\(place.code) airport \(area)") }
        queries.append(area)

        for query in queries where !query.isEmpty {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = query
            if let item = try? await MKLocalSearch(request: request).start().mapItems.first {
                let c = item.placemark.coordinate
                result.lat = c.latitude
                result.lon = c.longitude
                result.countryID = countryID(lon: c.longitude, lat: c.latitude) ?? ""
                return result
            }
        }
        return result
    }

    /// Hotel if the roster names one, else the city the airport serves, else the airport itself.
    static func coordinate(forStation code: String, hotel: String) async -> CLLocationCoordinate2D? {
        guard let airport = Airports.find(code) else { return nil }
        let near = CLLocationCoordinate2D(latitude: airport.lat, longitude: airport.lon)
        let region = MKCoordinateRegion(center: near, latitudinalMeters: 80_000, longitudinalMeters: 80_000)
        for query in [hotel, "\(code) city centre"] where !query.isEmpty {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = query
            request.region = region
            if let item = try? await MKLocalSearch(request: request).start().mapItems.first {
                return item.placemark.coordinate
            }
        }
        return near
    }

    /// Town or city name for the header ("Istanbul"), from Apple's reverse geocoder.
    static func cityName(at coordinate: CLLocationCoordinate2D) async -> String? {
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let placemark = try? await CLGeocoder().reverseGeocodeLocation(location).first
        let parts = [placemark?.locality, placemark?.administrativeArea].compactMap { $0 }
        guard let first = parts.first else { return nil }
        return parts.count > 1 && parts[1] != first ? "\(first), \(parts[1])" : first
    }

    /// Even-odd point-in-polygon test against the bundled world shapes.
    static func countryID(lon: Double, lat: Double) -> String? {
        for country in WorldGeometry.countries {
            var inside = false
            for ring in country.rings where ring.count > 2 {
                var j = ring.count - 1
                for i in 0..<ring.count {
                    let a = ring[i], b = ring[j]
                    if (a.y > lat) != (b.y > lat),
                       lon < (b.x - a.x) * (lat - a.y) / (b.y - a.y) + a.x {
                        inside.toggle()
                    }
                    j = i
                }
            }
            if inside { return country.id }
        }
        return nil
    }
}
