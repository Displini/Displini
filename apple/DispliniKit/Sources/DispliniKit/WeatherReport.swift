import Foundation

/// What the weather is at an airport, from the report (METAR) that it sends out once or twice an hour.
public struct WeatherReport: Equatable, Sendable {
    public enum Kind: Sendable {
        case clear, mostlyClear, partlyCloudy, mostlyCloudy, cloudy, fog, rain, snow, thunder
    }

    public let kind: Kind
    public let time: Date
    /// Of the airport.
    public let latitude: Double
    public let longitude: Double

    public init(kind: Kind, time: Date, latitude: Double, longitude: Double) {
        (self.kind, self.time, self.latitude, self.longitude) = (kind, time, latitude, longitude)
    }

    /// An older report no longer says what the weather is now.
    public func isCurrent(at now: Date) -> Bool { abs(now.timeIntervalSince(time)) < 2 * 3600 }

    public func emoji(at now: Date) -> String {
        let isDay = Self.isDay(at: now, latitude: latitude, longitude: longitude)
        return switch kind {
        case .clear: isDay ? "☀️" : "🌙"
        case .mostlyClear: isDay ? "🌤️" : "🌙"
        case .partlyCloudy: isDay ? "⛅️" : "☁️"
        case .mostlyCloudy: isDay ? "🌥️" : "☁️"
        case .cloudy: "☁️"
        case .fog: "🌫️"
        case .rain: "🌧️"
        case .snow: "🌨️"
        case .thunder: "⛈️"
        }
    }

    // MARK: Finding the nearest one

    /// Asks for all airports in an area of about 200 by 200 km. Its middle is rounded to a tenth of a degree, about
    /// 10 km, so that it doesn't say where the person is.
    public static func address(latitude: Double, longitude: Double) -> URL? {
        guard abs(latitude) <= 90, abs(longitude) <= 180 else { return nil }
        let middle = (latitude: (latitude * 10).rounded() / 10, longitude: (longitude * 10).rounded() / 10)
        // Degrees of longitude get narrower towards the poles.
        let width = 1 / max(0.1, cos(middle.latitude * .pi / 180))
        let corners = [
            max(-90, middle.latitude - 1), max(-180, middle.longitude - width),
            min(90, middle.latitude + 1), min(180, middle.longitude + width),
        ]
        let box = corners.map { String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), $0) }
        return URL(string: "https://aviationweather.gov/api/data/metar?format=json&bbox=" + box.joined(separator: ","))
    }

    /// The nearest airport within 100 km with a recent report that says something about the sky.
    public static func nearest(in data: Data, latitude: Double, longitude: Double, now: Date) -> WeatherReport? {
        guard let stations = try? JSONDecoder().decode([Station].self, from: data) else { return nil }
        func distance(_ report: WeatherReport) -> Double {
            let north = report.latitude - latitude
            let east = (report.longitude - longitude) * cos(latitude * .pi / 180)
            return (north * north + east * east).squareRoot() * 111
        }
        return stations.compactMap(\.report)
            .filter { $0.isCurrent(at: now) && distance($0) <= 100 }
            .min { distance($0) < distance($1) }
    }

    private struct Station: Decodable {
        let lat: Double?, lon: Double?, obsTime: Double?, rawOb: String?

        var report: WeatherReport? {
            guard let lat, let lon, let obsTime, let rawOb, let kind = Kind(metar: rawOb) else { return nil }
            return WeatherReport(kind: kind, time: Date(timeIntervalSince1970: obsTime), latitude: lat, longitude: lon)
        }
    }

    /// Whether the sun is up, to within a quarter of an hour or so.
    static func isDay(at date: Date, latitude: Double, longitude: Double) -> Bool {
        let days = date.timeIntervalSince1970 / 86400
        // 21 December 2000 at 13:37 UTC, when the sun stood furthest south.
        let sinceSolstice = days - 11312.57
        let tilt = -23.44 * cos(2 * .pi * sinceSolstice / 365.2422) * .pi / 180
        let hourAngle = ((days - days.rounded(.down)) * 360 - 180 + longitude) * .pi / 180
        let north = latitude * .pi / 180
        return sin(north) * sin(tilt) + cos(north) * cos(tilt) * cos(hourAngle) > sin(-0.83 * .pi / 180)
    }
}

extension WeatherReport.Kind {
    /// Reads a report such as "METAR EHEH 311455Z AUTO 24012KT 9999 -RA BKN012 OVC020 08/06 Q1009 NOSIG".
    /// Nil when it says nothing about the sky, which happens at airports without the instrument for it.
    public init?(metar: String) {
        var words = metar.split(separator: " ").map(String.init)
        while let first = words.first, ["METAR", "SPECI", "COR"].contains(first) { words.removeFirst() }
        // The name of the airport could look like weather.
        words = Array(words.dropFirst())
        // After these come a forecast and remarks.
        if let end = words.firstIndex(where: { ["NOSIG", "TEMPO", "BECMG", "RMK"].contains($0) }) {
            words = Array(words[..<end])
        }

        let codes = words.compactMap(Self.weatherCodes)
        func has(_ wanted: Set<String>) -> Bool { codes.contains { !wanted.isDisjoint(with: $0) } }
        if has(["TS"]) { self = .thunder; return }
        if has(["SN", "SG", "PL", "GR", "GS"]) { self = .snow; return }
        if has(["RA", "DZ", "UP"]) { self = .rain; return }
        // Not for patches of fog, or fog that is lower than a person.
        if codes.contains(where: { $0.contains("FG") && $0.isDisjoint(with: ["MI", "BC", "PR"]) }) { self = .fog; return }

        // The layer that covers most of the sky counts.
        let layers: [(String, Self)] = [
            ("OVC", .cloudy), ("VV", .cloudy), ("BKN", .mostlyCloudy), ("SCT", .partlyCloudy), ("FEW", .mostlyClear),
        ]
        for (code, kind) in layers where words.contains(where: { $0.hasPrefix(code) }) { self = kind; return }
        guard words.contains(where: { ["CAVOK", "SKC", "CLR", "NSC", "NCD"].contains($0) }) else { return nil }
        self = .clear
    }

    private static let knownCodes: Set<String> = [
        "MI", "BC", "PR", "DR", "BL", "SH", "TS", "FZ", "DZ", "RA", "SN", "SG", "IC", "PL", "GR", "GS", "UP",
        "BR", "FG", "FU", "VA", "DU", "SA", "HZ", "PY", "PO", "SQ", "FC", "SS", "DS",
    ]

    /// "+TSRA" gives TS and RA. Nil for anything else than weather at the airport itself, so also for "VCSH".
    private static func weatherCodes(in word: String) -> Set<String>? {
        var rest = Substring(word)
        if let first = rest.first, "+-".contains(first) { rest.removeFirst() }
        guard !rest.isEmpty, rest.count.isMultiple(of: 2) else { return nil }
        var codes: Set<String> = []
        while !rest.isEmpty {
            let code = String(rest.prefix(2))
            guard knownCodes.contains(code) else { return nil }
            codes.insert(code)
            rest = rest.dropFirst(2)
        }
        return codes
    }
}
