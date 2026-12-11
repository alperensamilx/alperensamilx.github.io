import SwiftUI
import Observation
import CoreLocation

// MARK: - Domain types

enum AppTab: String, CaseIterable {
    case today = "Today"
    case roster = "Roster"
    case city = "City"
    case kit = "Kit"
    case atlas = "Atlas"

    var icon: String {
        switch self {
        case .today: "sun.max"
        case .roster: "calendar"
        case .city: "mappin.and.ellipse"
        case .kit: "briefcase"
        case .atlas: "globe"
        }
    }
}

enum CrewRole: String, Codable {
    case cabin, pilot
}

enum RestLocation: String {
    case home, away
}

enum NearbyCategory: String, CaseIterable, Identifiable {
    case eat, coffee, pharmacy, atm, supermarket, mall, store, sights

    var id: String { rawValue }

    var label: String {
        switch self {
        case .eat: "Eat"
        case .coffee: "Coffee"
        case .sights: "Sights"
        case .pharmacy: "Pharmacy"
        case .atm: "ATM"
        case .supermarket: "Supermarket"
        case .mall: "Mall"
        case .store: "Store"
        }
    }

    // Used as the MKLocalSearch natural-language query.
    var searchTerm: String {
        switch self {
        case .eat: "Restaurant"
        case .coffee: "Cafe"
        case .sights: "Museum"
        case .pharmacy: "Pharmacy"
        case .atm: "ATM"
        case .supermarket: "Supermarket"
        case .mall: "Shopping mall"
        case .store: "Convenience store"
        }
    }
}

enum Currency: String, CaseIterable {
    case TRY, USD, EUR, GBP

    var symbol: String {
        switch self {
        case .TRY: "₺"
        case .USD: "$"
        case .EUR: "€"
        case .GBP: "£"
        }
    }
}

struct KitItem: Identifiable, Codable, Equatable {
    var id: String = UUID().uuidString
    var label: String
}

struct KitGroup: Identifiable, Codable, Equatable {
    var id: String = UUID().uuidString
    var name: String
    var items: [KitItem]
}


// MARK: - Roster types

enum RosterDayType: String, Codable, CaseIterable {
    case duty, cfr, standby, irOff, off

    var name: String {
        switch self {
        case .duty: "Duty"
        case .cfr: "CFR"
        case .standby: "Standby"
        case .irOff: "ER off"
        case .off: "Day off"
        }
    }
}

enum CalendarCell {
    case blank
    case day(Date)
}

// MARK: - App model

@Observable
final class AppModel {
    // Navigation & appearance
    var tab: AppTab = .today
    var themeOverride: AppTheme? {
        didSet { UserDefaults.standard.set(themeOverride?.rawValue ?? "system", forKey: "themeOverride") }
    }
    var showingSettings = false

    // User data, saved on device whenever it changes
    var profile: Profile { didSet { save() } }
    var days: [String: UserDay] { didSet { save() } }
    var showingProfile = false

    // Ticker
    var now = Date()

    // Rest calculator
    var restStart = AppModel.time(hour: 6, minute: 50)
    var restEnd = AppModel.time(hour: 13, minute: 10)
    var restLocation: RestLocation = .away

    // City
    var fxAmount = "60"
    var fxFrom: Currency = .USD

    // Nearby (MapKit) — defaults to the practical essentials; mall/market/store are opt-in.
    var nearbyCategories: Set<NearbyCategory> = [.eat, .pharmacy]

    // Kit
    var kitGroups: [KitGroup] { didSet { save() } }
    var kitDone: Set<String> { didSet { save() } }

    // Atlas places the user added by hand
    var places: [CustomPlace] { didSet { save(); syncCustomAirports() } }

    // Roster
    var displayedMonth: Date
    var selectedDate: Date

    init() {
        // Light by default; "System" is stored as "system" so it survives relaunch.
        let storedTheme = UserDefaults.standard.string(forKey: "themeOverride") ?? AppTheme.light.rawValue
        themeOverride = AppTheme(rawValue: storedTheme)
        let stored = UserDataStore.load()
        profile = stored.profile
        days = stored.days
        kitGroups = stored.kit ?? AppModel.defaultKit(for: stored.profile.role)
        kitDone = Set(stored.kitDone ?? [])
        places = stored.places ?? []
        let today = AppModel.calendar.startOfDay(for: Date())
        selectedDate = today
        displayedMonth = AppModel.calendar.dateInterval(of: .month, for: today)?.start ?? today
        syncCustomAirports()
    }

    /// Removes every roster day; profile, kit and places stay.
    func clearRoster() {
        days = [:]
    }

    /// Wipes everything on this iPhone and returns to sign-up.
    func resetAll() {
        days = [:]
        places = []
        kitDone = []
        kitGroups = AppModel.defaultKit(for: .cabin)
        tab = .today
        profile = Profile()
    }

    private func save() {
        UserDataStore.save(UserData(profile: profile, days: days, kit: kitGroups, kitDone: Array(kitDone),
                                      places: places))
    }

    private func syncCustomAirports() {
        var map: [String: Airports.Airport] = [:]
        for place in places where !place.code.isEmpty {
            guard let lat = place.lat, let lon = place.lon else { continue }
            map[place.code] = Airports.Airport(code: place.code, lon: lon, lat: lat, country: place.countryID)
        }
        Airports.custom = map
    }

    var role: CrewRole { profile.role }

    // MARK: Ticker

    func tick() {
        now = Date()
    }

    // MARK: Rest calculator

    static func time(hour: Int, minute: Int) -> Date {
        AppModel.calendar.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
    }

    static func minutesOfDay(_ date: Date) -> Int {
        let c = AppModel.calendar.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    static func hhmm(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }

    var dutyMinutes: Int {
        let start = Self.minutesOfDay(restStart)
        let end = Self.minutesOfDay(restEnd)
        return ((end - start) % 1440 + 1440) % 1440
    }

    var minRestMinutes: Int {
        max(restLocation == .home ? 720 : 600, dutyMinutes)
    }

    var dutyLengthString: String { Self.hhmm(dutyMinutes) }
    var minRestString: String { Self.hhmm(minRestMinutes) }

    var restClosesString: String {
        let absolute = Self.minutesOfDay(restEnd) + minRestMinutes
        return Self.hhmm(absolute % 1440) + (absolute >= 1440 ? " +1d" : "")
    }

    var fdpNote: String {
        "Basic maximum FDP is 13:00 for an acclimatised report between 06:00 and 13:29, "
            + "shorter for early, late or multi-sector days. This duty: \(dutyLengthString)."
    }

    // MARK: Currency

    private static let fxRatesToTRY: [Currency: Double] = [.USD: 43.62, .EUR: 47.51, .GBP: 55.30, .TRY: 1]

    private static let fxFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        formatter.groupingSeparator = ","
        formatter.decimalSeparator = "."
        return formatter
    }()

    var fxRows: [(currency: Currency, value: String)] {
        let amount = Double(fxAmount.replacingOccurrences(of: ",", with: ".")) ?? 0
        let fromRate = Self.fxRatesToTRY[fxFrom] ?? 1
        return Currency.allCases.filter { $0 != fxFrom }.map { currency in
            let toRate = Self.fxRatesToTRY[currency] ?? 1
            let converted = amount * fromRate / toRate
            let formatted = Self.fxFormatter.string(from: NSNumber(value: converted)) ?? "0.00"
            return (currency, currency.symbol + formatted)
        }
    }

    // MARK: Kit

    static func defaultKit(for role: CrewRole) -> [KitGroup] {
        [
            KitGroup(name: "Documents", items: [
                KitItem(label: "Passport"),
                KitItem(label: role == .cabin ? "Crew ID" : "Licence + medical"),
            ]),
            KitGroup(name: "Uniform", items: [
                KitItem(label: "Uniform pressed"),
                KitItem(label: "Spare shirt"),
            ]),
            KitGroup(name: "Layover", items: [
                KitItem(label: "Phone charger + adapter"),
                KitItem(label: "Gym kit"),
            ]),
        ]
    }

    func addKitItem(_ label: String, to groupID: String) {
        let text = label.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, let i = kitGroups.firstIndex(where: { $0.id == groupID }) else { return }
        kitGroups[i].items.append(KitItem(label: text))
    }

    func removeKitItem(_ itemID: String) {
        for i in kitGroups.indices {
            kitGroups[i].items.removeAll { $0.id == itemID }
        }
        kitDone.remove(itemID)
    }

    func addKitGroup(_ name: String) {
        let text = name.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        kitGroups.append(KitGroup(name: text, items: []))
    }

    func removeKitGroup(_ groupID: String) {
        if let group = kitGroups.first(where: { $0.id == groupID }) {
            group.items.forEach { kitDone.remove($0.id) }
        }
        kitGroups.removeAll { $0.id == groupID }
    }

    var kitTotal: Int {
        kitGroups.reduce(0) { $0 + $1.items.count }
    }

    var kitDoneCount: Int {
        kitGroups.reduce(0) { total, group in
            total + group.items.filter { kitDone.contains($0.id) }.count
        }
    }

    var kitAllDone: Bool {
        kitTotal > 0 && kitDoneCount == kitTotal
    }

    var kitHint: String {
        kitAllDone ? "ready to roll" : "packed"
    }

    func toggleKitItem(_ id: String) {
        if kitDone.contains(id) {
            kitDone.remove(id)
        } else {
            kitDone.insert(id)
        }
    }


}
