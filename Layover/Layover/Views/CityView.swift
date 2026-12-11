import SwiftUI
import CoreLocation

struct CityView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    @State private var location = LocationProvider()
    @State private var placeName: String?

    private var kicker: String {
        if location.coordinate != nil, let placeName { return "\(placeName.uppercased()) · NEAR YOU" }
        return "\(model.cityStation.code) · \(model.cityStation.label)"
    }

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 0) {
            Kicker(kicker)
                .padding(.top, 10)
                .padding(.bottom, 3)
            ScreenTitle("City")
                .padding(.bottom, 16)
            NearbyCard(location: location)
                .padding(.bottom, 14)
            QuickConvertCard()
        }
        .onAppear {
            // Ask once on first visit; afterwards refresh quietly while allowed.
            if location.status == .notDetermined || location.isAuthorized { location.request() }
        }
        .task(id: location.coordinate.map { "\(Int($0.latitude * 100)),\(Int($0.longitude * 100))" }) {
            guard let c = location.coordinate else { placeName = nil; return }
            placeName = await PlaceLookup.cityName(at: c)
        }
    }
}

// MARK: - Quick convert (Shop filter only)

private struct QuickConvertCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 0) {
            (Text("Quick convert ")
                .font(.hanken(13, .bold))
            + Text("· approximate rates, not live")
                .font(.hanken(13, .semibold))
                .foregroundStyle(p.secondary))
                .padding(.bottom, 10)

            HStack(spacing: 10) {
                TextField("Amount", text: $model.fxAmount)
                    .keyboardType(.decimalPad)
                    .font(.hanken(16, .bold))
                    .monospacedDigit()
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(p.fill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(p.hairline, lineWidth: 1))
                    .accessibilityLabel("Amount")
                SegmentedPill(options: [(Currency.USD, "USD"), (Currency.EUR, "EUR"), (Currency.TRY, "TRY")],
                              selection: $model.fxFrom)
                    .frame(width: 180)
            }
            .padding(.bottom, 8)

            let rows = model.fxRows
            ForEach(rows.indices, id: \.self) { index in
                let row = rows[index]
                VStack(spacing: 0) {
                    if index > 0 { Hairline() }
                    HStack {
                        Text(row.currency.rawValue)
                            .font(.hanken(11.5, .heavy))
                            .tracking(0.46)
                            .foregroundStyle(p.secondary)
                            .frame(width: 52, alignment: .leading)
                        Spacer()
                        Text(row.value)
                            .font(.hanken(19, .heavy))
                            .monospacedDigit()
                    }
                    .padding(.vertical, 4)
                    .frame(minHeight: 44)
                }
            }
        }
        .padding(EdgeInsets(top: 16, leading: 18, bottom: 6, trailing: 18))
        .card()
    }
}

// MARK: - Nearby (MapKit)

private struct NearbyCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State private var service = NearbyPlacesService()
    let location: LocationProvider
    @State private var stationCenter: CLLocationCoordinate2D?

    private var station: AppModel.CityStation { model.cityStation }
    private var center: CLLocationCoordinate2D? { location.coordinate ?? stationCenter }
    private var usingMyLocation: Bool { location.coordinate != nil }
    private var searchKey: String {
        let c = center.map { String(format: "%.3f,%.3f", $0.latitude, $0.longitude) } ?? "none"
        return "\(model.nearbyCategories.map(\.rawValue).sorted())|\(c)"
    }

    private var fallbackTitle: String {
        station.hotel.isEmpty ? "Around \(station.code)" : "Near \(station.hotel)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(usingMyLocation ? "Near you" : fallbackTitle)
                    .font(.hanken(13, .bold))
                Spacer(minLength: 8)
                locationControl
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 10)

            if location.isDenied || location.failed {
                Text(location.isDenied
                     ? "Location is off for Layover — turn it on in Settings to search near you."
                     : "Couldn't get your location — showing \(station.code) instead.")
                    .font(.hanken(12))
                    .foregroundStyle(p.secondary)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 10)
            }

            CategoryChips()
                .padding(.bottom, 12)

            Group {
                if service.isLoading {
                    Text("Searching…")
                        .font(.hanken(12.5))
                        .foregroundStyle(p.secondary)
                } else if service.results.isEmpty {
                    Text(service.hasSearched
                         ? "Nothing found nearby for these categories."
                         : "Pick a category above to search nearby.")
                        .font(.hanken(12.5))
                        .foregroundStyle(p.secondary)
                } else {
                    EmptyView()
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 14)

            if !service.results.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(service.results.enumerated()), id: \.element.id) { index, place in
                        VStack(spacing: 0) {
                            if index > 0 { Hairline() }
                            NearbyRow(place: place)
                        }
                    }
                }
                .padding(.bottom, 4)
            }
        }
        .card()
        .task(id: station) {
            stationCenter = await PlaceLookup.coordinate(forStation: station.code, hotel: station.hotel)
        }
        .task(id: searchKey) {
            guard let center else { return }
            await service.search(categories: model.nearbyCategories, around: center)
        }
    }

    @ViewBuilder
    private var locationControl: some View {
        if location.isLocating {
            Text("Locating…")
                .font(.hanken(12, .semibold))
                .foregroundStyle(p.secondary)
        } else if location.isDenied {
            Button("Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .font(.hanken(12, .bold))
            .foregroundStyle(p.accentText)
        } else {
            Button(usingMyLocation ? "Refresh" : "Use my location") {
                location.request()
            }
            .font(.hanken(12, .bold))
            .foregroundStyle(p.accentText)
        }
    }
}

private struct CategoryChips: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(NearbyCategory.allCases) { category in
                    let on = model.nearbyCategories.contains(category)
                    Button {
                        if on {
                            model.nearbyCategories.remove(category)
                        } else {
                            model.nearbyCategories.insert(category)
                        }
                    } label: {
                        Text(category.label)
                            .font(.hanken(12, .bold))
                            .foregroundStyle(on ? p.onAccent : p.secondary)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 34)
                            .background(on ? p.accent : p.fill, in: Capsule())
                    }
                    .buttonStyle(PressScale(0.96))
                }
            }
            .padding(.horizontal, 18)
        }
    }
}

private struct NearbyRow: View {
    @Environment(\.palette) private var p
    let place: NearbyPlace

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(place.name)
                    .font(.hanken(14, .bold))
                Text(place.address ?? place.category.label)
                    .font(.hanken(11.5))
                    .foregroundStyle(p.secondary)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(place.distanceLabel)
                    .font(.hanken(12.5, .bold))
                    .monospacedDigit()
                Text(place.category.label.uppercased())
                    .font(.hanken(9.5, .heavy))
                    .tracking(0.3)
                    .foregroundStyle(p.tertiary)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .frame(minHeight: 50)
    }
}

