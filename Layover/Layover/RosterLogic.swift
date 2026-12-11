import Foundation

// Everything here is derived from the user's own profile and roster entries.

extension AppModel {

    // MARK: Day keys

    private static let keyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = AppModel.gmt
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func key(_ date: Date) -> String { keyFormatter.string(from: date) }

    static func date(fromKey key: String) -> Date? { keyFormatter.date(from: key) }

    func day(for date: Date) -> UserDay? { days[Self.key(date)] }

    func setDay(_ day: UserDay?, for date: Date) {
        days[Self.key(date)] = day
    }

    // MARK: Formatting

    /// The whole app works in GMT, like crew rosters do.
    static let gmt = TimeZone(identifier: "GMT")!

    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = gmt
        return c
    }()

    static func format(_ date: Date, _ pattern: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.timeZone = gmt
        f.dateFormat = pattern
        return f.string(from: date)
    }

    static func clock(_ date: Date) -> String { format(date, "HH:mm") }

    static func duration(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        return m == 0 ? "\(h) h" : String(format: "%d h %02d", h, m)
    }

    var localClock: String { Self.clock(now) }

    // MARK: Persona

    var userName: String { profile.name }

    var firstName: String {
        profile.name.split(separator: " ").first.map(String.init) ?? ""
    }

    var userInitials: String {
        String(profile.name.split(separator: " ").compactMap { $0.first }.prefix(2)).uppercased()
    }

    var roleWord: String { profile.role == .cabin ? "cabin crew" : "cockpit crew" }

    var roleLine: String {
        let roleText = profile.role == .cabin ? "Cabin crew" : "Cockpit"
        let parts = [roleText, profile.rank, profile.base].filter { !$0.isEmpty }
        return parts.joined(separator: " · ")
    }

    var greeting: String {
        let hour = Calendar.current.component(.hour, from: now)
        let part = hour < 5 ? "Good evening" : hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening"
        return firstName.isEmpty ? "\(part)." : "\(part), \(firstName)."
    }

    var todayKicker: String {
        let dateText = Self.format(now, "EEEE d MMMM").uppercased()
        guard let day = day(for: now) else { return dateText }
        return "\(dateText) · \(day.type.name.uppercased())"
    }

    // MARK: Flights

    var allFlights: [UserFlight] {
        days.values.flatMap(\.flights).sorted { $0.departure < $1.departure }
    }

    /// The flight in the air now, or the next one to depart.
    var nextFlight: UserFlight? {
        allFlights.first { $0.arrival > now }
    }

    var nextFlightInAir: Bool {
        guard let f = nextFlight else { return false }
        return f.departure <= now
    }

    /// Report is taken before the first flight of the duty day.
    var nextReport: Date? {
        guard let f = nextFlight else { return nil }
        let firstOfDay = day(for: f.departure)?.flights.map(\.departure).min() ?? f.departure
        return firstOfDay.addingTimeInterval(-Double(profile.reportMinutes) * 60)
    }

    /// The next flight after `nextFlight` that brings the user back to base.
    var returnFlight: UserFlight? {
        guard let f = nextFlight, f.to != profile.base else { return nil }
        return allFlights.first { $0.departure > f.departure && $0.to == profile.base }
    }

    var returnReport: Date? {
        guard let r = returnFlight else { return nil }
        return r.departure.addingTimeInterval(-Double(profile.reportMinutes) * 60)
    }

    /// Countdown label and value for the flight card.
    var countdown: (label: String, value: String)? {
        guard let f = nextFlight else { return nil }
        let target: Date, label: String
        if let report = nextReport, now < report {
            target = report; label = "Report \(Self.clock(report))"
        } else if now < f.departure {
            target = f.departure; label = "Departs \(Self.clock(f.departure))"
        } else {
            target = f.arrival; label = "Lands \(Self.clock(f.arrival))"
        }
        let t = max(0, Int(target.timeIntervalSince(now)))
        if t >= 48 * 3600 {
            return (label, "in \(t / 86400) d \((t / 3600) % 24) h")
        }
        return (label, String(format: "T–%02d:%02d:%02d", t / 3600, (t / 60) % 60, t % 60))
    }

    // MARK: Layover

    struct LayoverInfo {
        let station: String
        let minutes: Int?
        let hotel: String
        let onward: UserFlight?
    }

    var nextLayover: LayoverInfo? {
        guard let f = nextFlight, f.to != profile.base else { return nil }
        let onward = allFlights.first { $0.departure > f.arrival && $0.from == f.to }
        let minutes = onward.map { Int($0.departure.timeIntervalSince(f.arrival) / 60) }
        let hotel = day(for: f.departure)?.hotel ?? ""
        return LayoverInfo(station: f.to, minutes: minutes, hotel: hotel, onward: onward)
    }

    // MARK: Rest from the roster

    struct DutyRest {
        let start: Date
        let end: Date
        let restEnd: Date
        let station: String?     // away rest station; nil = home
        let fromRoster: Bool     // rest end given by the roster, not calculated
        var dutyMinutes: Int { Int(end.timeIntervalSince(start) / 60) }
        var restMinutes: Int { Int(restEnd.timeIntervalSince(end) / 60) }
    }

    /// Every duty with its rest: the roster's own figures when it has them,
    /// otherwise report before the first flight to 30 min after the last, with
    /// the simplified floors (12 h home, 10 h away, never less than the duty).
    var dutyRests: [DutyRest] {
        days.values.compactMap { day -> DutyRest? in
            if let start = day.dutyStart, let end = day.dutyEnd {
                let station = day.restStation
                let restEnd = day.restEnd ?? end.addingTimeInterval(Self.minRest(duty: end.timeIntervalSince(start), away: station != nil))
                return DutyRest(start: start, end: end, restEnd: restEnd, station: station, fromRoster: day.restEnd != nil)
            }
            guard let first = day.flights.first, let last = day.flights.last else { return nil }
            let start = first.departure.addingTimeInterval(-Double(profile.reportMinutes) * 60)
            let end = last.arrival.addingTimeInterval(30 * 60)
            let station: String? = last.to == profile.base || last.to.isEmpty ? nil : last.to
            let restEnd = end.addingTimeInterval(Self.minRest(duty: end.timeIntervalSince(start), away: station != nil))
            return DutyRest(start: start, end: end, restEnd: restEnd, station: station, fromRoster: false)
        }
        .sorted { $0.start < $1.start }
    }

    private static func minRest(duty: TimeInterval, away: Bool) -> TimeInterval {
        max(away ? 10 * 3600 : 12 * 3600, duty)
    }

    /// The duty you are on or resting from, else the next one.
    var currentDutyRest: DutyRest? {
        dutyRests.first { $0.restEnd > now }
    }

    // MARK: City

    struct CityStation: Equatable {
        let code: String
        let label: String   // "ON LAYOVER", "NEXT LAYOVER", "HOME BASE"
        let hotel: String
    }

    /// Where the City tab looks when location is off: the layover you are on,
    /// else the next one, else home base.
    var cityStation: CityStation {
        let base = profile.base
        if let last = allFlights.last(where: { $0.arrival <= now }), last.to != base,
           nextFlight.map({ $0.from == last.to && $0.departure > now }) ?? true {
            return CityStation(code: last.to, label: "ON LAYOVER", hotel: day(for: last.departure)?.hotel ?? "")
        }
        if let next = allFlights.first(where: { $0.departure > now && $0.to != base }) {
            return CityStation(code: next.to, label: "NEXT LAYOVER", hotel: day(for: next.departure)?.hotel ?? "")
        }
        return CityStation(code: base, label: "HOME BASE", hotel: "")
    }

    // MARK: Day ribbon

    /// Report, wheels up, on blocks, hotel (one hour after landing).
    var ribbonTimes: [Date]? {
        guard let f = nextFlight, let report = nextReport else { return nil }
        return [report, f.departure, f.arrival, f.arrival.addingTimeInterval(3600)]
    }

    var ribbonProgress: Double {
        guard let nodes = ribbonTimes else { return 0 }
        if now >= nodes[nodes.count - 1] { return 1 }
        guard now > nodes[0] else { return 0 }
        for i in 0..<(nodes.count - 1) where now >= nodes[i] && now < nodes[i + 1] {
            let span = nodes[i + 1].timeIntervalSince(nodes[i])
            let frac = span > 0 ? now.timeIntervalSince(nodes[i]) / span : 0
            return (Double(i) + frac) / Double(nodes.count - 1)
        }
        return 0
    }

    // MARK: Roster month

    func shiftMonth(_ delta: Int) {
        if let d = AppModel.calendar.date(byAdding: .month, value: delta, to: displayedMonth) {
            displayedMonth = d
        }
    }

    var monthTitle: String { Self.format(displayedMonth, "MMMM yyyy") }

    var monthDates: [Date] {
        let cal = AppModel.calendar
        guard let range = cal.range(of: .day, in: .month, for: displayedMonth) else { return [] }
        return range.compactMap { cal.date(byAdding: .day, value: $0 - 1, to: displayedMonth) }
    }

    /// Monday-first grid with leading and trailing blanks.
    var rosterCalendarCells: [CalendarCell] {
        let weekday = AppModel.calendar.component(.weekday, from: displayedMonth) // 1 = Sunday
        let leading = (weekday + 5) % 7
        var cells: [CalendarCell] = Array(repeating: .blank, count: leading)
        cells.append(contentsOf: monthDates.map { .day($0) })
        let trailing = (7 - cells.count % 7) % 7
        cells.append(contentsOf: Array(repeating: .blank, count: trailing))
        return cells
    }

    var rosterStatsString: String {
        var counts: [RosterDayType: Int] = [:]
        var block = 0
        for date in monthDates {
            guard let d = day(for: date) else { continue }
            counts[d.type, default: 0] += 1
            block += d.flights.reduce(0) { $0 + $1.blockMinutes }
        }
        let parts = RosterDayType.allCases.compactMap { type -> String? in
            let n = counts[type] ?? 0
            guard n > 0 || type == .duty else { return nil }
            return "\(n) \(type == .duty || type == .standby || type == .off ? type.name.lowercased() : type.name)"
        }
        return parts.joined(separator: " · ") + " · block " + Self.hhmm(block)
    }

    // MARK: Atlas

    struct StationStamp: Identifiable {
        let code: String
        let lastVisit: Date
        let visits: Int
        var id: String { code }
    }

    /// Destinations away from base, most recent first (past and upcoming).
    var stamps: [StationStamp] {
        var byCode: [String: (Date, Int)] = [:]
        for f in allFlights where f.to != profile.base && !f.to.isEmpty {
            let current = byCode[f.to]
            byCode[f.to] = (max(current?.0 ?? .distantPast, f.arrival), (current?.1 ?? 0) + 1)
        }
        return byCode.map { StationStamp(code: $0.key, lastVisit: $0.value.0, visits: $0.value.1) }
            .sorted { $0.lastVisit > $1.lastVisit }
    }

    var visitedCountries: Set<String> {
        let flown = stamps.compactMap { Airports.find($0.code)?.country }
        return Set((flown + places.map(\.countryID)).filter { !$0.isEmpty })
    }

    /// Stations flown plus places added by hand (counted once each).
    var stationCount: Int {
        let flown = Set(stamps.map(\.code))
        let extra = places.filter { $0.code.isEmpty || !flown.contains($0.code) }
        return flown.count + extra.count
    }

    var totalBlockMinutes: Int {
        allFlights.reduce(0) { $0 + $1.blockMinutes }
    }
}
