import Foundation

// MARK: - User-entered data (stored on device only)

struct Profile: Codable, Equatable {
    var name: String = ""
    var role: CrewRole = .cabin
    var rank: String = ""
    var base: String = ""
    var reportMinutes: Int = 60   // report time before the first departure

    var isComplete: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && Airports.clean(base).count == 3
    }
}

struct UserFlight: Codable, Identifiable, Equatable {
    var id = UUID()
    var number: String = ""
    var from: String = ""
    var to: String = ""
    var departure: Date
    var arrival: Date

    var blockMinutes: Int {
        max(0, Int(arrival.timeIntervalSince(departure) / 60))
    }
}

struct UserDay: Codable, Equatable {
    var type: RosterDayType
    var note: String = ""
    var flights: [UserFlight] = []
    var hotel: String = ""
    // Duty period from the roster (GMT), when it gives one.
    var dutyStart: Date?
    var dutyEnd: Date?
    var restEnd: Date?        // when the minimum rest after this duty ends
    var restStation: String?  // set when that rest is taken away from base
}

/// A country / city / airport the user added to the Atlas by hand.
struct CustomPlace: Codable, Identifiable, Equatable {
    var id = UUID()
    var code: String = ""      // airport code, optional
    var city: String = ""
    var country: String = ""
    var lat: Double?
    var lon: Double?
    var countryID: String = "" // ISO numeric id, matches world-countries.json

    var title: String { code.isEmpty ? city : "\(code) · \(city)" }
}

struct UserData: Codable {
    var profile = Profile()
    var days: [String: UserDay] = [:]
    var kit: [KitGroup]?
    var kitDone: [String]?
    var places: [CustomPlace]?
}

enum UserDataStore {
    private static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("layover-data.json")
    }

    static func load() -> UserData {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(UserData.self, from: data) else {
            return UserData()
        }
        return decoded
    }

    static func save(_ userData: UserData) {
        guard let data = try? JSONEncoder().encode(userData) else { return }
        try? data.write(to: url, options: .atomic)
    }
}

// MARK: - Airports known to the Atlas map
// code, longitude, latitude, ISO 3166-1 numeric country code (matches world-countries.json ids).

enum Airports {
    struct Airport {
        let code: String
        let lon: Double
        let lat: Double
        let country: String
    }

    static func find(_ code: String) -> Airport? {
        let key = code.uppercased()
        return byCode[key] ?? custom[key]
    }

    /// Airports the user added in the Atlas, kept in sync by AppModel.
    static var custom: [String: Airport] = [:]

    /// Uppercased letters only, at most three.
    static func clean(_ code: String) -> String {
        String(code.uppercased().filter(\.isLetter).prefix(3))
    }

    private static let byCode: [String: Airport] = {
        var map: [String: Airport] = [:]
        for (code, lon, lat, country) in table {
            map[code] = Airport(code: code, lon: lon, lat: lat, country: country)
        }
        return map
    }()

    private static let table: [(String, Double, Double, String)] = [
        // Türkiye & Cyprus
        ("IST", 28.75, 41.27, "792"), ("SAW", 29.31, 40.90, "792"), ("ESB", 32.99, 40.13, "792"),
        ("ADB", 27.16, 38.29, "792"), ("AYT", 30.80, 36.90, "792"), ("DLM", 28.79, 36.71, "792"),
        ("BJV", 27.66, 37.25, "792"), ("TZX", 40.00, 40.99, "792"), ("GZT", 37.48, 36.95, "792"),
        ("KYA", 32.56, 37.98, "792"), ("ADA", 35.28, 36.98, "792"), ("ECN", 33.50, 35.15, "196"),
        ("LCA", 33.62, 34.88, "196"),
        // Europe
        ("LHR", -0.45, 51.47, "826"), ("LGW", -0.19, 51.15, "826"), ("STN", 0.24, 51.89, "826"),
        ("MAN", -2.27, 53.35, "826"), ("EDI", -3.37, 55.95, "826"), ("BHX", -1.75, 52.45, "826"),
        ("COV", -1.48, 52.37, "826"), ("DUB", -6.27, 53.42, "372"), ("CDG", 2.55, 49.01, "250"),
        ("ORY", 2.36, 48.72, "250"), ("NCE", 7.21, 43.66, "250"), ("LYS", 5.08, 45.73, "250"),
        ("AMS", 4.76, 52.31, "528"), ("BRU", 4.48, 50.90, "056"), ("FRA", 8.57, 50.03, "276"),
        ("MUC", 11.79, 48.35, "276"), ("BER", 13.50, 52.37, "276"), ("HAM", 9.99, 53.63, "276"),
        ("DUS", 6.77, 51.29, "276"), ("CGN", 7.14, 50.87, "276"), ("STR", 9.22, 48.69, "276"),
        ("MAD", -3.57, 40.49, "724"), ("BCN", 2.08, 41.30, "724"), ("FCO", 12.25, 41.80, "380"),
        ("MXP", 8.72, 45.63, "380"), ("VCE", 12.35, 45.51, "380"), ("NAP", 14.29, 40.88, "380"),
        ("ATH", 23.94, 37.94, "300"), ("SKG", 22.97, 40.52, "300"), ("VIE", 16.57, 48.11, "040"),
        ("ZRH", 8.56, 47.46, "756"), ("GVA", 6.11, 46.24, "756"), ("CPH", 12.65, 55.62, "208"),
        ("ARN", 17.92, 59.65, "752"), ("GOT", 12.28, 57.66, "752"), ("OSL", 11.10, 60.19, "578"),
        ("HEL", 24.96, 60.32, "246"), ("WAW", 20.97, 52.17, "616"), ("PRG", 14.26, 50.10, "203"),
        ("BUD", 19.26, 47.43, "348"), ("OTP", 26.10, 44.57, "642"), ("SOF", 23.41, 42.70, "100"),
        ("BEG", 20.31, 44.82, "688"), ("ZAG", 16.07, 45.74, "191"), ("PRN", 21.04, 42.57, ""),
        ("SKP", 21.62, 41.96, "807"), ("TIA", 19.72, 41.41, "008"), ("SJJ", 18.33, 43.82, "070"),
        ("LIS", -9.13, 38.77, "620"), ("OPO", -8.68, 41.24, "620"), ("KBP", 30.89, 50.35, "804"),
        ("TBS", 44.95, 41.67, "268"), ("GYD", 50.05, 40.47, "031"), ("EVN", 44.40, 40.15, "051"),
        ("SVO", 37.41, 55.97, "643"), ("LED", 30.26, 59.80, "643"), ("KIV", 28.93, 46.93, "498"),
        ("MLA", 14.48, 35.86, "470"), ("RIX", 23.97, 56.92, "428"), ("VNO", 25.29, 54.63, "440"),
        ("TLL", 24.83, 59.41, "233"),
        // Middle East
        ("DXB", 55.36, 25.25, "784"), ("AUH", 54.65, 24.43, "784"), ("DOH", 51.61, 25.27, "634"),
        ("BAH", 50.63, 26.27, "048"), ("KWI", 47.97, 29.24, "414"), ("RUH", 46.70, 24.96, "682"),
        ("JED", 39.16, 21.68, "682"), ("MED", 39.70, 24.55, "682"), ("AMM", 35.99, 31.72, "400"),
        ("BEY", 35.49, 33.82, "422"), ("TLV", 34.89, 32.01, "376"), ("CAI", 31.41, 30.12, "818"),
        ("HRG", 33.80, 27.18, "818"), ("MCT", 58.28, 23.59, "512"), ("IKA", 51.15, 35.42, "364"),
        ("BGW", 44.23, 33.26, "368"), ("EBL", 43.96, 36.24, "368"),
        // Asia
        ("NRT", 140.39, 35.77, "392"), ("HND", 139.78, 35.55, "392"), ("KIX", 135.24, 34.43, "392"),
        ("ICN", 126.45, 37.46, "410"), ("PEK", 116.58, 40.08, "156"), ("PKX", 116.41, 39.51, "156"),
        ("PVG", 121.81, 31.14, "156"), ("CAN", 113.30, 23.39, "156"), ("HKG", 113.92, 22.31, "344"),
        ("TPE", 121.23, 25.08, "158"), ("BKK", 100.75, 13.69, "764"), ("SIN", 103.99, 1.36, "702"),
        ("KUL", 101.71, 2.75, "458"), ("CGK", 106.66, -6.13, "360"), ("DPS", 115.17, -8.75, "360"),
        ("MNL", 121.02, 14.51, "608"), ("SGN", 106.66, 10.82, "704"), ("HAN", 105.81, 21.22, "704"),
        ("DEL", 77.10, 28.56, "356"), ("BOM", 72.87, 19.09, "356"), ("BLR", 77.71, 13.20, "356"),
        ("KHI", 67.16, 24.91, "586"), ("ISB", 72.83, 33.55, "586"), ("LHE", 74.40, 31.52, "586"),
        ("DAC", 90.40, 23.84, "050"), ("CMB", 79.88, 7.18, "144"), ("MLE", 73.53, 4.19, "462"),
        ("KTM", 85.36, 27.70, "524"), ("TAS", 69.28, 41.26, "860"), ("ALA", 77.04, 43.35, "398"),
        ("NQZ", 71.47, 51.02, "398"), ("ASB", 58.36, 37.99, "795"), ("FRU", 74.48, 43.06, "417"),
        ("DYU", 68.83, 38.54, "762"),
        // Africa
        ("JNB", 28.24, -26.13, "710"), ("CPT", 18.60, -33.97, "710"), ("NBO", 36.93, -1.32, "404"),
        ("MBA", 39.59, -4.03, "404"), ("ADD", 38.80, 8.98, "231"), ("KGL", 30.14, -1.97, "646"),
        ("EBB", 32.44, 0.04, "800"), ("DAR", 39.20, -6.88, "834"), ("ZNZ", 39.22, -6.22, "834"),
        ("LOS", 3.32, 6.58, "566"), ("ABV", 7.26, 9.01, "566"), ("ACC", -0.17, 5.61, "288"),
        ("CMN", -7.59, 33.37, "504"), ("RAK", -8.04, 31.61, "504"), ("ALG", 3.21, 36.69, "012"),
        ("TUN", 10.23, 36.85, "788"), ("DKR", -17.49, 14.74, "686"), ("MRU", 57.68, -20.43, "480"),
        ("SEZ", 55.52, -4.67, "690"), ("KRT", 32.55, 15.59, "729"), ("TIP", 13.16, 32.66, "434"),
        // Americas
        ("JFK", -73.78, 40.64, "840"), ("EWR", -74.17, 40.69, "840"), ("IAD", -77.46, 38.95, "840"),
        ("BOS", -71.01, 42.36, "840"), ("ORD", -87.90, 41.98, "840"), ("ATL", -84.43, 33.64, "840"),
        ("MIA", -80.29, 25.80, "840"), ("IAH", -95.34, 29.98, "840"), ("DFW", -97.04, 32.90, "840"),
        ("LAX", -118.41, 33.94, "840"), ("SFO", -122.38, 37.62, "840"), ("SEA", -122.31, 47.45, "840"),
        ("DEN", -104.67, 39.86, "840"), ("YYZ", -79.63, 43.68, "124"), ("YUL", -73.74, 45.47, "124"),
        ("YVR", -123.18, 49.19, "124"), ("MEX", -99.07, 19.44, "484"), ("CUN", -86.88, 21.04, "484"),
        ("PTY", -79.38, 9.07, "591"), ("BOG", -74.15, 4.70, "170"), ("MDE", -75.42, 6.16, "170"),
        ("LIM", -77.11, -12.02, "604"), ("SCL", -70.79, -33.39, "152"), ("EZE", -58.54, -34.82, "032"),
        ("GRU", -46.47, -23.43, "076"), ("GIG", -43.25, -22.81, "076"), ("CCS", -66.99, 10.60, "862"),
        ("HAV", -82.41, 22.99, "192"), ("UIO", -78.36, -0.13, "218"),
        // Oceania
        ("SYD", 151.18, -33.95, "036"), ("MEL", 144.84, -37.67, "036"), ("AKL", 174.79, -37.01, "554"),
    ]
}
