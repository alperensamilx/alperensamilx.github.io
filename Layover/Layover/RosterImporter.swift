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
        let cal = Calendar.current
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

        let cal = Calendar.current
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
        if line.contains(/\bIR\b/) { return .irOff }
        if line.contains(/\b(SBY|STANDBY|RES|RESERVE|CALL FOR ROSTER)\b/) { return .standby }
        if line.contains(/\b(OFF|DAY OFF|REQ|LEAVE)\b/) { return .off }
        return nil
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
            f.dateFormat = "yyyyMMdd"
        } else {
            f.dateFormat = "yyyyMMdd'T'HHmmss"
        }
        return f.date(from: value)
    }
}
