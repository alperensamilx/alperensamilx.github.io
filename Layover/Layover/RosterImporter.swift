import Foundation
import PDFKit

/// Reads a roster file (PDF text or an .ics calendar export) and turns it into roster days.
/// The parser looks for lines with a flight number, two airport codes and two times,
/// plus day markers such as OFF, IR and SBY. Times are read as written in the file.
enum RosterImporter {

    struct Result {
        var days: [String: UserDay] = [:]
        var flightCount: Int { days.values.reduce(0) { $0 + $1.flights.count } }
        var isEmpty: Bool { days.isEmpty }
    }

    static func read(url: URL) -> Result {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        if url.pathExtension.lowercased() == "ics",
           let text = try? String(contentsOf: url, encoding: .utf8) {
            return parseICS(text)
        }
        if let pdf = PDFDocument(url: url), let text = pdf.string {
            return parseText(text)
        }
        if let text = try? String(contentsOf: url, encoding: .utf8) {
            return parseText(text)
        }
        return Result()
    }

    // MARK: - Plain text (PDF)

    private static let months = ["JAN": 1, "FEB": 2, "MAR": 3, "APR": 4, "MAY": 5, "JUN": 6,
                                 "JUL": 7, "AUG": 8, "SEP": 9, "OCT": 10, "NOV": 11, "DEC": 12]

    private static let stopWords: Set<String> = Set([
        "DEP", "ARR", "STD", "STA", "ATD", "ATA", "ETD", "ETA", "OFF", "SBY", "RES", "DHD", "UTC",
        "LCL", "REP", "RPT", "BLK", "FDP", "CHK", "PAX", "HTL", "MON", "TUE", "WED", "THU", "FRI",
        "SAT", "SUN", "THE", "AND", "FOR", "DAY", "REQ", "LVE", "ANN", "SIM", "GND", "TRG", "CRS",
    ]).union(months.keys)

    static func parseText(_ text: String) -> Result {
        if let crewPlan = parseCrewPlan(text), !crewPlan.isEmpty { return crewPlan }
        var result = Result()
        let year = Calendar.current.component(.year, from: Date())
        let docYear = firstYear(in: text) ?? year
        var currentDate: Date?

        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.uppercased()
            var rest = line
            if let (date, range) = findDate(in: line, defaultYear: docYear) {
                currentDate = date
                rest.removeSubrange(range)
            }
            guard let date = currentDate else { continue }
            let key = AppModel.key(date)

            if let flight = findFlight(in: rest, on: date) {
                var day = result.days[key] ?? UserDay(type: .duty)
                day.type = .duty
                day.flights.append(flight)
                result.days[key] = day
                continue
            }
            if let hotel = findHotel(in: rawLine), result.days[key] != nil {
                result.days[key]?.hotel = hotel
                continue
            }
            if result.days[key] == nil, let type = dayMarker(in: rest) {
                result.days[key] = UserDay(type: type)
            }
        }
        for key in result.days.keys {
            result.days[key]?.flights.sort { $0.departure < $1.departure }
        }
        return result
    }

    private static func firstYear(in text: String) -> Int? {
        guard let match = text.firstMatch(of: /\b(20[2-4]\d)\b/) else { return nil }
        return Int(match.1)
    }

    /// Supports 08.08.2026, 08/08/2026, 2026-08-08, 08AUG26, 08 AUG 2026 and 08 AUG.
    private static func findDate(in line: String, defaultYear: Int) -> (Date, Range<String.Index>)? {
        let cal = AppModel.calendar
        func make(_ y: Int, _ m: Int, _ d: Int) -> Date? {
            guard (1...12).contains(m), (1...31).contains(d) else { return nil }
            return cal.date(from: DateComponents(year: y, month: m, day: d))
        }
        if let m = line.firstMatch(of: /\b(20\d\d)-(\d{2})-(\d{2})\b/),
           let date = make(Int(m.1)!, Int(m.2)!, Int(m.3)!) { return (date, m.range) }
        if let m = line.firstMatch(of: /\b(\d{1,2})[.\/](\d{1,2})[.\/](20\d\d|\d\d)\b/) {
            var y = Int(m.3)!; if y < 100 { y += 2000 }
            if let date = make(y, Int(m.2)!, Int(m.1)!) { return (date, m.range) }
        }
        if let m = line.firstMatch(of: /\b(\d{1,2})\s?(JAN|FEB|MAR|APR|MAY|JUN|JUL|AUG|SEP|OCT|NOV|DEC)[A-Z]*\s?(20\d\d|\d\d)?\b/) {
            var y = defaultYear
            if let yy = m.3, let v = Int(yy) { y = v < 100 ? v + 2000 : v }
            if let month = months[String(m.2)], let date = make(y, month, Int(m.1)!) { return (date, m.range) }
        }
        return nil
    }

    private static func findFlight(in line: String, on date: Date) -> UserFlight? {
        guard let num = line.firstMatch(of: /\b([A-Z]{2}|[A-Z]\d|\d[A-Z])\s?(\d{1,4})[A-Z]?\b/) else { return nil }
        let after = String(line[num.range.upperBound...])

        let codes = after.matches(of: /\b([A-Z]{3})\b/).map { String($0.1) }.filter { !stopWords.contains($0) }
        let known = codes.filter { Airports.find($0) != nil }
        let airports = known.count >= 2 ? known : codes
        let times = after.matches(of: /\b([01]\d|2[0-3]):?([0-5]\d)\b/).map { (Int($0.1)!, Int($0.2)!) }
        guard airports.count >= 2, times.count >= 2 else { return nil }

        let cal = AppModel.calendar
        guard let dep = cal.date(bySettingHour: times[0].0, minute: times[0].1, second: 0, of: date),
              var arr = cal.date(bySettingHour: times[1].0, minute: times[1].1, second: 0, of: date) else { return nil }
        if arr <= dep { arr = arr.addingTimeInterval(86400) }
        return UserFlight(number: "\(num.1)\(num.2)", from: airports[0], to: airports[1],
                          departure: dep, arrival: arr)
    }

    private static func findHotel(in line: String) -> String? {
        guard let m = line.firstMatch(of: /(?i)\b(?:hotel|htl)\s*[:\-]?\s+(.{3,60})$/) else { return nil }
        return String(m.1).trimmingCharacters(in: .whitespaces)
    }

    private static func dayMarker(in line: String) -> RosterDayType? {
        if line.contains(/\b(IR|ER)\b/) { return .irOff }
        if line.contains(/\b(CFR|CALL FOR ROSTER)\b/) { return .cfr }
        if line.contains(/\b(SBY|STANDBY|RES|RESERVE)\b/) { return .standby }
        if line.contains(/\b(OFF|DAY OFF|REQ|LEAVE)\b/) { return .off }
        return nil
    }

    // MARK: - "Ekip Planlama Sistemi" monthly programme (Turkish Airlines)

    private static let turkishMonths = ["OCA": 1, "SUB": 2, "MAR": 3, "NIS": 4, "MAY": 5, "HAZ": 6,
                                        "TEM": 7, "AGU": 8, "EYL": 9, "EKI": 10, "KAS": 11, "ARA": 12]

    /// Reads the monthly crew programme PDF. Flight lines in its GMT section look like
    /// "TK044 IST/23:00 CPT/11DEC2026" followed by the arrival time; the date is the
    /// arrival date (GMT). A row of one code per day gives the day types:
    /// IBB/IBC/BI day off, IBX non-counted day off (shown as IR off), CFR call for roster.
    static func parseCrewPlan(_ text: String) -> Result? {
        let upper = text.uppercased()
        guard upper.contains("EKIP PLANLAMA") || upper.contains("AYLIK UCUS PROGRAMI") else { return nil }

        var result = Result()
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let local = AppModel.calendar

        // Flights (GMT section only: those lines carry a full date).
        let flightPattern = /(TK\s?\d{1,4})\s+(P\s+)?([A-Z]{3})\/(\d{1,2}):(\d{2})\s+([A-Z]{3})\/(\d{2})([A-Z]{3})(\d{4})\s+(\d{1,2}):(\d{2})/
        var flights: [UserFlight] = []
        var seen = Set<String>()
        for m in upper.matches(of: flightPattern) {
            guard let month = months[String(m.8)],
                  let arr = utc.date(from: DateComponents(year: Int(m.9), month: month, day: Int(m.7),
                                                          hour: Int(m.10), minute: Int(m.11))),
                  var dep = utc.date(from: DateComponents(year: Int(m.9), month: month, day: Int(m.7),
                                                          hour: Int(m.4), minute: Int(m.5))) else { continue }
            if dep >= arr { dep = dep.addingTimeInterval(-86400) }
            let number = String(m.1).replacingOccurrences(of: " ", with: "")
            let id = "\(number)-\(dep.timeIntervalSince1970)"
            guard seen.insert(id).inserted else { continue }
            flights.append(UserFlight(number: number, from: String(m.3), to: String(m.6),
                                      departure: dep, arrival: arr))
        }

        // Day codes: the first line made only of short codes, one per day of the period.
        if let period = upper.firstMatch(of: /PERIOD:\s*(\d{2})([A-Z]{3})/),
           let month = turkishMonths[String(period.2)] {
            let year = flights.first.map { local.component(.year, from: $0.arrival) }
                ?? crewPlanYear(upper, periodMonth: month)
            let codeLine = upper.components(separatedBy: .newlines).first { line in
                let tokens = line.split(separator: " ")
                return tokens.count >= 28 && tokens.allSatisfy { $0.count >= 2 && $0.count <= 4 && $0.allSatisfy(\.isLetter) }
            }
            if let codeLine,
               let start = local.date(from: DateComponents(year: year, month: month, day: Int(period.1))) {
                for (index, code) in codeLine.split(separator: " ").enumerated() {
                    guard let date = local.date(byAdding: .day, value: index, to: start) else { continue }
                    let code = String(code)
                    result.days[AppModel.key(date)] = UserDay(type: crewPlanDayType(code), note: code)
                }
            }
        }

        for flight in flights {
            let key = AppModel.key(flight.departure)
            var day = result.days[key] ?? UserDay(type: .duty)
            day.type = .duty
            day.flights.append(flight)
            result.days[key] = day
        }

        // Layover hotels from the legend ("DAC Crown Plaza Airport Hotel ...").
        var hotels: [String: String] = [:]
        for line in text.components(separatedBy: .newlines) {
            guard let m = line.firstMatch(of: /^([A-Z]{3})\s+(.*\b[Hh][Oo][Tt][Ee][Ll]\b.*)$/) else { continue }
            var name = String(m.2)
            for cut in [" STATION INFO", " None", " http", " IBS."] {
                if let r = name.range(of: cut) { name = String(name[..<r.lowerBound]) }
            }
            hotels[String(m.1)] = name.trimmingCharacters(in: .whitespaces)
        }
        let sorted = flights.sorted { $0.departure < $1.departure }
        for (i, flight) in sorted.enumerated() {
            guard let hotel = hotels[flight.to], i + 1 < sorted.count, sorted[i + 1].from == flight.to,
                  sorted[i + 1].departure.timeIntervalSince(flight.arrival) > 8 * 3600 else { continue }
            let key = AppModel.key(flight.arrival)
            var day = result.days[key] ?? UserDay(type: .duty)
            day.hotel = hotel
            result.days[key] = day
        }

        // Duty periods and rest: "GMB: 06ARA 15:00 ... GMS: 07ARA 00:20 UGS: 8:50 YI/YDS: DAC/24:10",
        // and "DSB: 09ARA 20:59" for the end of the rest back at base.
        if let period = upper.firstMatch(of: /PERIOD:\s*(\d{2})([A-Z]{3})/),
           let periodMonth = turkishMonths[String(period.2)] {
            let baseYear = flights.first.map { local.component(.year, from: $0.arrival) }
                ?? crewPlanYear(upper, periodMonth: periodMonth)
            func stamp(_ d: Substring, _ mon: Substring, _ h: Substring, _ m: Substring) -> Date? {
                guard let month = turkishMonths[String(mon)] else { return nil }
                let year = month < periodMonth ? baseYear + 1 : baseYear
                return utc.date(from: DateComponents(year: year, month: month, day: Int(d), hour: Int(h), minute: Int(m)))
            }
            struct Duty { var start: Date; var end: Date; var station: String?; var rest: Int? }
            var duties: [Duty] = []
            let dutyPattern = /GMB:\s*(\d{2})([A-Z]{3})\s+(\d{1,2}):(\d{2})(?:(?!GMB:)[\s\S])*?GMS:\s*(\d{2})([A-Z]{3})\s+(\d{1,2}):(\d{2})\s+UGS:\s*\d+:\d{2}(?:\s+YI\/YDS:\s*([A-Z]{3})\/(\d+):(\d{2}))?/
            for m in upper.matches(of: dutyPattern) {
                guard let start = stamp(m.1, m.2, m.3, m.4), let end = stamp(m.5, m.6, m.7, m.8), end > start else { continue }
                var duty = Duty(start: start, end: end)
                if let st = m.9, let h = m.10, let mm = m.11, let hh = Int(h), let mi = Int(mm) {
                    duty.station = String(st); duty.rest = hh * 60 + mi
                }
                if !duties.contains(where: { $0.start == start }) { duties.append(duty) }
            }
            duties.sort { $0.start < $1.start }
            let homeRests = upper.matches(of: /DSB:\s*(\d{2})([A-Z]{3})\s+(\d{1,2}):(\d{2})/)
                .compactMap { stamp($0.1, $0.2, $0.3, $0.4) }
            for duty in duties {
                let restEnd: Date?
                if let minutes = duty.rest {
                    restEnd = duty.end.addingTimeInterval(Double(minutes) * 60)
                } else {
                    // The home rest that follows this duty, before the next duty starts.
                    let next = duties.first { $0.start > duty.start }?.start ?? .distantFuture
                    restEnd = homeRests.filter { $0 > duty.end && $0 <= next.addingTimeInterval(36 * 3600) }.min()
                }
                // File the duty on the day of its first flight, so it sits with its flights.
                let first = flights.filter { $0.departure >= duty.start && $0.departure < duty.end }
                    .map(\.departure).min() ?? duty.start
                let key = AppModel.key(first)
                var day = result.days[key] ?? UserDay(type: .duty)
                day.dutyStart = duty.start
                day.dutyEnd = duty.end
                day.restEnd = restEnd
                day.restStation = duty.station
                result.days[key] = day
            }
        }

        for key in result.days.keys {
            result.days[key]?.flights.sort { $0.departure < $1.departure }
            if !(result.days[key]?.flights.isEmpty ?? true) { result.days[key]?.note = "" }
        }
        return result
    }

    private static func crewPlanDayType(_ code: String) -> RosterDayType {
        switch code {
        case "IBX": .irOff
        case "IBB", "IBC", "BI", "IBS", "OFF": .off
        case "CFR": .cfr
        case "SBY", "RES": .standby
        default: .duty
        }
    }

    /// Year of the period when no flight gives it: "Printed 21NOV2026" for a December roster.
    private static func crewPlanYear(_ upper: String, periodMonth: Int) -> Int {
        let fallback = Calendar.current.component(.year, from: Date())
        guard let m = upper.firstMatch(of: /PRINTED\s+\d{2}([A-Z]{3})(\d{4})/),
              let printedMonth = months[String(m.1)], let year = Int(m.2) else { return fallback }
        return periodMonth < printedMonth ? year + 1 : year
    }

    // MARK: - Calendar export (.ics)

    static func parseICS(_ text: String) -> Result {
        var result = Result()
        let unfolded = text.replacingOccurrences(of: "\r\n ", with: "").replacingOccurrences(of: "\n ", with: "")
        for block in unfolded.components(separatedBy: "BEGIN:VEVENT").dropFirst() {
            var fields: [String: String] = [:]
            for line in block.components(separatedBy: .newlines) {
                guard let colon = line.firstIndex(of: ":") else { continue }
                let name = line[..<colon].split(separator: ";").first.map(String.init) ?? ""
                fields[name] = String(line[line.index(after: colon)...])
            }
            guard let summary = fields["SUMMARY"]?.uppercased(),
                  let start = fields["DTSTART"].flatMap(icsDate) else { continue }
            let key = AppModel.key(start)
            let end = fields["DTEND"].flatMap(icsDate) ?? start

            let codes = summary.matches(of: /\b([A-Z]{3})\b/).map { String($0.1) }.filter { !stopWords.contains($0) }
            if let num = summary.firstMatch(of: /\b([A-Z]{2}|[A-Z]\d|\d[A-Z])\s?(\d{1,4})\b/), codes.count >= 2 {
                var day = result.days[key] ?? UserDay(type: .duty)
                day.type = .duty
                day.flights.append(UserFlight(number: "\(num.1)\(num.2)", from: codes[0], to: codes[1],
                                              departure: start, arrival: max(end, start)))
                result.days[key] = day
            } else if result.days[key] == nil, let type = dayMarker(in: summary) {
                result.days[key] = UserDay(type: type, note: fields["SUMMARY"] ?? "")
            }
        }
        return result
    }

    private static func icsDate(_ value: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        if value.hasSuffix("Z") {
            f.timeZone = TimeZone(identifier: "UTC")
            f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        } else if value.count == 8 {
            f.timeZone = AppModel.gmt
            f.dateFormat = "yyyyMMdd"
        } else {
            f.dateFormat = "yyyyMMdd'T'HHmmss"
        }
        return f.date(from: value)
    }
}
