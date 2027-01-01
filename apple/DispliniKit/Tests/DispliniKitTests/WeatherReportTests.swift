import Foundation
import Testing
@testable import DispliniKit

struct WeatherReportTests {
    private let now = Date(timeIntervalSince1970: 1_798_729_200) // 31 December 2026, 15:00 UTC

    @Test(arguments: [
        ("METAR EHEH 311455Z AUTO 24012KT 9999 -RA BKN012 OVC020 08/06 Q1009 NOSIG", WeatherReport.Kind.rain),
        ("EHAM 311455Z 24012KT CAVOK 08/02 Q1020", .clear),
        ("METAR EHRD 311455Z AUTO 24012KT 9999 FEW030 SCT045 BKN080 08/02 Q1020", .mostlyCloudy),
        ("METAR EHGG 311455Z AUTO 24012KT 9999 FEW045CB 08/02 Q1020", .mostlyClear),
        ("SPECI COR KJFK 311451Z 24012KT 2SM +TSRA BR OVC008 08/06 A2992 RMK AO2", .thunder),
        ("METAR EHBK 311455Z AUTO 24004KT 0300 R21/0550 FZFG VV001 M01/M01 Q1020", .fog),
        ("METAR EHBK 311455Z AUTO 24004KT 9000 BCFG NCD 01/01 Q1020", .clear),
        ("METAR EHBK 311455Z AUTO 24004KT 2000 -SHRASN OVC010 01/01 Q1020", .snow),
        // Rain near the airport, rain earlier and rain in the forecast don't count.
        ("METAR EHEH 311455Z AUTO 24012KT 9999 VCSH SCT030 08/06 Q1009 RERA TEMPO RA BKN010", .partlyCloudy),
    ])
    func readsAReport(metar: String, kind: WeatherReport.Kind) {
        #expect(WeatherReport.Kind(metar: metar) == kind)
    }

    @Test func aReportWithoutTheSkySaysNothing() {
        #expect(WeatherReport.Kind(metar: "METAR EHEH 311455Z AUTO 24012KT 9999 ////// 08/06 Q1009") == nil)
        #expect(WeatherReport.Kind(metar: "") == nil)
        // The airport's own name isn't weather.
        #expect(WeatherReport.Kind(metar: "METAR RASN 311455Z 24012KT 9999 08/06 Q1009") == nil)
    }

    @Test func takesTheNearestRecentReport() {
        let data = Data("""
        [{"icaoId":"EHAM","lat":52.3,"lon":4.77,"obsTime":1798728900,"rawOb":"METAR EHAM 311455Z 24012KT CAVOK 08/02 Q1020"},
         {"icaoId":"EHEH","lat":51.45,"lon":5.39,"obsTime":1798728900,"rawOb":"METAR EHEH 311455Z 24012KT 9999 RA OVC010 08/02 Q1020"},
         {"icaoId":"EHVK","lat":51.65,"lon":5.7,"obsTime":1798718000,"rawOb":"METAR EHVK 311153Z 24012KT CAVOK 08/02 Q1020"},
         {"icaoId":"EHXX","lat":null,"lon":5.7}]
        """.utf8)
        #expect(WeatherReport.nearest(in: data, latitude: 51.44, longitude: 5.48, now: now)?.kind == .rain)
        // EHVK is nearer, but its report is three hours old.
        #expect(WeatherReport.nearest(in: data, latitude: 51.65, longitude: 5.69, now: now)?.kind == .rain)
        #expect(WeatherReport.nearest(in: data, latitude: 48.85, longitude: 2.35, now: now) == nil)
        #expect(WeatherReport.nearest(in: Data(), latitude: 51.44, longitude: 5.48, now: now) == nil)
    }

    @Test func sendsOnlyARoughArea() {
        let address = WeatherReport.address(latitude: 51.4416, longitude: 5.4697)?.absoluteString
        #expect(address == "https://aviationweather.gov/api/data/metar?format=json&bbox=50.4,3.9,52.4,7.1")
        #expect(address == WeatherReport.address(latitude: 51.4099, longitude: 5.5321)?.absoluteString)
    }

    @Test func theSunMakesPlaceForTheMoonAtNight() {
        let report = WeatherReport(kind: .clear, time: now, latitude: 51.45, longitude: 5.39)
        // Sunset in Eindhoven is at about 15:37 UTC that day, and sunrise at about 7:45.
        #expect(report.emoji(at: now) == "☀️")
        #expect(report.emoji(at: now.addingTimeInterval(3600)) == "🌙")
        #expect(report.emoji(at: now.addingTimeInterval(16 * 3600)) == "🌙")
        #expect(report.emoji(at: now.addingTimeInterval(17.5 * 3600)) == "☀️")
    }
}
