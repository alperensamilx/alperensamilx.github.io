import SwiftUI
import Observation
import CoreLocation

// MARK: - Domain types

enum AppTab: String, CaseIterable {
    case today = "Today"
    case roster = "Roster"
    case rest = "Rest"
    case city = "City"
    case kit = "Kit"
    case atlas = "Atlas"

    var icon: String {
        switch self {
        case .today: "sun.max"
        case .roster: "calendar"
        case .rest: "moon"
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

enum CityFilter: String, CaseIterable {
    case all = "All"
    case eat = "Eat"
    case coffee = "Coffee"
    case see = "See"
    case shop = "Shop"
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

struct Friend: Identifiable {
    let id: String
    let name: String
    let role: String
    let cities: Int?          // nil for freshly added friends -> "new"
    let lhrCount: Int         // times flown to the current layover city (LHR)
    let topAirports: [String]
    let mutual: Int

    var initials: String {
        String(name.split(separator: " ").compactMap { $0.first }.prefix(2)).uppercased()
    }
    var citiesLabel: String {
        cities.map { "\($0) cities" } ?? "new"
    }
    var chips: [String] {
        topAirports.isEmpty ? ["no log yet"] : topAirports
    }
}

struct Venue: Identifiable {
    let category: CityFilter
    let name: String
    let isCrewFav: Bool
    let tag: String?
    let price: String
    let distance: String
    let blurb: String

    var id: String { name }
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

struct ShiftRow: Identifiable {
    enum Pill { case light, dark }
    let time: String
    let label: String
    let pill: Pill?

    var id: String { time }
}

// MARK: - Roster types

enum RosterDayType: String, Codable, CaseIterable {
    case duty, standby, irOff, off

    var name: String {
        switch self {
        case .duty: "Duty"
        case .standby: "Standby"
        case .irOff: "IR off"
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
    var themeOverride: AppTheme?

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
    var cityFilter: CityFilter = .all
    var fxAmount = "60"
    var fxFrom: Currency = .GBP

    // Nearby (MapKit) — defaults to the practical essentials; mall/market/store are opt-in.
    static let hotelCoordinate = CLLocationCoordinate2D(latitude: 51.5174, longitude: -0.1200)
    var nearbyCategories: Set<NearbyCategory> = [.eat, .pharmacy]

    // Kit
    var kitGroups: [KitGroup] { didSet { save() } }
    var kitDone: Set<String> { didSet { save() } }

    // Crew network
    var addedFriends: [Friend] = []
    var tipsSent: Set<String> = []
    var expandedFriends: Set<String> = []
    var newFriendName = ""

    // Roster
    var displayedMonth: Date
    var selectedDate: Date

    init() {
        let stored = UserDataStore.load()
        profile = stored.profile
        days = stored.days
        kitGroups = stored.kit ?? AppModel.defaultKit(for: stored.profile.role)
        kitDone = Set(stored.kitDone ?? [])
        let today = Calendar.current.startOfDay(for: Date())
        selectedDate = today
        displayedMonth = Calendar.current.dateInterval(of: .month, for: today)?.start ?? today
    }

    private func save() {
        UserDataStore.save(UserData(profile: profile, days: days, kit: kitGroups, kitDone: Array(kitDone)))
    }

    var role: CrewRole { profile.role }

    // MARK: Ticker

    func tick() {
        now = Date()
    }

    private static func clockFormatter(_ identifier: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        formatter.timeZone = TimeZone(identifier: identifier)
        return formatter
    }
    private static let cityFormatter = clockFormatter("Europe/London")

    var cityClock: String { Self.cityFormatter.string(from: now) }

    // MARK: Rest calculator

    static func time(hour: Int, minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
    }

    static func minutesOfDay(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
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

    static let shiftRows: [ShiftRow] = [
        ShiftRow(time: "14:30", label: "Last caffeine of the day", pill: nil),
        ShiftRow(time: "17–19:00", label: "Daylight walk — the parks do it", pill: .light),
        ShiftRow(time: "20:30", label: "Dinner light; skip the nightcap", pill: nil),
        ShiftRow(time: "23:00", label: "Lights out — 07:00 alarm, 8 h", pill: .dark),
    ]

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

    // MARK: City guide

    static let venues: [Venue] = [
        Venue(category: .eat, name: "Padella", isCrewFav: true, tag: nil, price: "$",
              distance: "14 min · Borough Market",
              blurb: "Fresh pasta, tiny prices; the queue moves. Pici cacio e pepe."),
        Venue(category: .eat, name: "Dishoom", isCrewFav: false, tag: "crew breakfast", price: "$$",
              distance: "9 min walk · Covent Garden",
              blurb: "Bacon naan and house chai — the morning fix."),
        Venue(category: .eat, name: "Flat Iron", isCrewFav: false, tag: "solo-friendly", price: "$$",
              distance: "10 min walk · Covent Garden",
              blurb: "One great steak, no ceremony; free ice cream on the way out."),
        Venue(category: .eat, name: "The Wolseley", isCrewFav: false, tag: nil, price: "$$$",
              distance: "18 min · Piccadilly",
              blurb: "The proper end-of-trip dinner. Book for 19:00."),
        Venue(category: .coffee, name: "Prufrock Coffee", isCrewFav: true, tag: nil, price: "$$",
              distance: "6 min walk · Leather Lane",
              blurb: "Serious flat white; quiet tables before 11."),
        Venue(category: .coffee, name: "Monmouth Coffee", isCrewFav: false, tag: nil, price: "$$",
              distance: "13 min · Covent Garden",
              blurb: "The classic — and beans to fly home with."),
        Venue(category: .coffee, name: "Kaffeine", isCrewFav: false, tag: "worth the trip", price: "$$",
              distance: "22 min · Fitzrovia",
              blurb: "Antipodean precision; the banana bread earns the walk."),
        Venue(category: .see, name: "St James’s Park, golden hour", isCrewFav: true, tag: "beats jet lag", price: "Free",
              distance: "20 min · Westminster",
              blurb: "Evening light over the lake, pelicans included. Walk on to the river."),
        Venue(category: .see, name: "Tate Modern", isCrewFav: false, tag: nil, price: "Free",
              distance: "15 min walk · Bankside",
              blurb: "Vast and free, late on Fri–Sat. The Turbine Hall alone."),
        Venue(category: .see, name: "Borough Market", isCrewFav: false, tag: nil, price: "Free",
              distance: "14 min · London Bridge",
              blurb: "Graze lunch among the stalls; closed Sundays."),
        Venue(category: .see, name: "Sky Garden", isCrewFav: false, tag: "book ahead", price: "Free",
              distance: "18 min · Fenchurch St",
              blurb: "The skyline from level 35 — free, but book the slot online."),
        Venue(category: .shop, name: "Liberty", isCrewFav: true, tag: "icon", price: "$$$",
              distance: "15 min · Soho",
              blurb: "Tudor timbers and print scarves — the souvenir that lasts."),
        Venue(category: .shop, name: "M&S Food Hall", isCrewFav: false, tag: "snack haul", price: "$",
              distance: "4 min walk",
              blurb: "Percy Pigs and shortbread — the fly-home haul."),
        Venue(category: .shop, name: "Daunt Books", isCrewFav: false, tag: "worth the trip", price: "$$",
              distance: "24 min · Marylebone",
              blurb: "Edwardian oak galleries; travel books shelved by country."),
        Venue(category: .shop, name: "Boots — late", isCrewFav: false, tag: "late-safe", price: "$",
              distance: "9 min walk",
              blurb: "Pharmacy run: melatonin, plasters, SPF."),
    ]

    var filteredVenues: [Venue] {
        cityFilter == .all ? Self.venues : Self.venues.filter { $0.category == cityFilter }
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

    // MARK: Crew network

    static let baseFriends: [Friend] = [
        Friend(id: "dilara", name: "Dilara S.", role: "Cabin · IST", cities: 44, lhrCount: 22,
               topAirports: ["LHR", "NRT", "CPT", "JFK"], mutual: 11),
        Friend(id: "hatice", name: "Hatice D.", role: "FO · IST", cities: 61, lhrCount: 9,
               topAirports: ["LHR", "SIN", "GRU", "SYD"], mutual: 14),
        Friend(id: "berkayu", name: "Berkay Can U.", role: "Purser · FRA", cities: 38, lhrCount: 5,
               topAirports: ["LHR", "BKK", "JNB"], mutual: 9),
        Friend(id: "ahmetk", name: "Ahmet Enes K.", role: "Cabin · AMS", cities: 27, lhrCount: 0,
               topAirports: ["JFK", "YYZ", "MAD"], mutual: 7),
    ]

    var allFriends: [Friend] {
        Self.baseFriends + addedFriends
    }

    var lhrFriends: [Friend] {
        allFriends.filter { $0.lhrCount > 0 }
    }

    func sendTips(to friendID: String) {
        tipsSent.insert(friendID)
    }

    func toggleExpanded(_ friendID: String) {
        if expandedFriends.contains(friendID) {
            expandedFriends.remove(friendID)
        } else {
            expandedFriends.insert(friendID)
        }
    }

    func addFriend() {
        let name = newFriendName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        addedFriends.append(Friend(id: "friend-\(Date().timeIntervalSince1970)", name: name,
                                   role: "Crew · new", cities: nil, lhrCount: 0,
                                   topAirports: [], mutual: 0))
        newFriendName = ""
    }
}
