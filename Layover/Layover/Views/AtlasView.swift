import SwiftUI

struct AtlasView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Kicker(model.profile.base.isEmpty ? "MY ATLAS" : "\(model.profile.base) BASE")
                .padding(.top, 10)
                .padding(.bottom, 3)
            ScreenTitle("Atlas")
                .padding(.bottom, 16)
            MapCard()
                .padding(.bottom, 8)
            SectionHeader("The log")
            LogCard()
                .padding(.bottom, 8)
            SectionHeader("Stamps")
            StampsCard()
                .padding(.bottom, 8)
            SectionHeader("My places")
            PlacesCard()
                .padding(.bottom, 8)
        }
    }
}

// MARK: - Map

private struct MapCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            WorldMapView()
            Text(caption)
                .font(.hanken(11.5))
                .foregroundStyle(p.secondary)
        }
        .padding(16)
        .card()
    }

    private var caption: String {
        var parts = ["Teal — flown", "filled square — home"]
        if let next = model.nextFlight?.to { parts.append("ringed — next: \(next)") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - The log

private struct LogCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        Grid(alignment: .topLeading, horizontalSpacing: 14, verticalSpacing: 16) {
            GridRow {
                stat("\(model.stationCount)", "stations")
                stat("\(model.visitedCountries.count)", "countries")
            }
            GridRow {
                stat("\(model.allFlights.count)", "flights logged")
                stat(AppModel.hhmm(model.totalBlockMinutes), "block hours")
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func stat(_ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.hanken(21, .heavy))
                .monospacedDigit()
            Text(caption)
                .font(.hanken(12))
                .foregroundStyle(p.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Stamps

private struct StampsCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p

    var body: some View {
        VStack(spacing: 0) {
            let stamps = model.stamps
            if stamps.isEmpty {
                Text("Stations you fly to show up here once you add duties in Roster.")
                    .font(.hanken(13))
                    .foregroundStyle(p.secondary)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(stamps.indices, id: \.self) { index in
                let stamp = stamps[index]
                let thisWeek = abs(stamp.lastVisit.timeIntervalSince(model.now)) < 7 * 86400
                VStack(spacing: 0) {
                    if index > 0 { Hairline() }
                    HStack(spacing: 10) {
                        Text(stamp.code)
                            .font(.hanken(14, .heavy))
                        if thisWeek {
                            TagPill(text: "THIS WEEK", foreground: p.accentText, background: p.accentSoft)
                        }
                        Spacer()
                        Text("\(stamp.visits)× · \(AppModel.format(stamp.lastVisit, "d MMM yyyy"))")
                            .font(.hanken(12))
                            .foregroundStyle(p.secondary)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 6)
                    .frame(minHeight: 46)
                }
            }
        }
        .padding(.vertical, 4)
        .card()
    }
}

// MARK: - Places added by hand

private struct PlacesCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.palette) private var p
    @State private var adding = false

    var body: some View {
        VStack(spacing: 0) {
            if model.places.isEmpty {
                Text("Add a country, city or airport yourself — it shows on the map and in your count.")
                    .font(.hanken(13))
                    .foregroundStyle(p.secondary)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(model.places) { place in
                VStack(spacing: 0) {
                    if place.id != model.places.first?.id { Hairline() }
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(place.title)
                                .font(.hanken(14, .heavy))
                            Text(place.lat == nil ? "\(place.country) · not on map" : place.country)
                                .font(.hanken(12))
                                .foregroundStyle(p.secondary)
                        }
                        Spacer()
                        Button {
                            model.places.removeAll { $0.id == place.id }
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 14))
                                .foregroundStyle(p.tertiary)
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove \(place.title)")
                    }
                    .padding(.leading, 18)
                    .padding(.trailing, 6)
                    .frame(minHeight: 50)
                }
            }
            Hairline()
            Button {
                adding = true
            } label: {
                Text("+ Add place")
                    .font(.hanken(13, .heavy))
                    .foregroundStyle(p.accentText)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.horizontal, 18)
            }
            .buttonStyle(.plain)
            .padding(.vertical, 4)
        }
        .padding(.vertical, 4)
        .card()
        .sheet(isPresented: $adding) {
            AddPlaceSheet()
                .environment(model)
                .tint(p.accent)
        }
    }
}

private struct AddPlaceSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft = CustomPlace()
    @State private var searching = false

    private var canSave: Bool {
        !draft.city.trimmingCharacters(in: .whitespaces).isEmpty
            && !draft.country.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Country (e.g. Japan)", text: $draft.country)
                        .textContentType(.countryName)
                    TextField("City (e.g. Osaka)", text: $draft.city)
                        .textContentType(.addressCity)
                    TextField("Airport code (optional, e.g. KIX)", text: $draft.code)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                } footer: {
                    Text("Apple Maps finds it on the map. Nothing else leaves your iPhone.")
                }
            }
            .navigationTitle("Add place")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if searching {
                        ProgressView()
                    } else {
                        Button("Add") { Task { await save() } }
                            .fontWeight(.bold)
                            .disabled(!canSave)
                    }
                }
            }
        }
    }

    private func save() async {
        searching = true
        var place = draft
        place.code = Airports.clean(place.code)
        place.city = place.city.trimmingCharacters(in: .whitespaces)
        place.country = place.country.trimmingCharacters(in: .whitespaces)
        place = await PlaceLookup.locate(place)
        model.places.append(place)
        searching = false
        dismiss()
    }
}
