import CoreLocation
import DispliniKit
import SwiftUI

/// The weather at the nearest airport, for the All day row of today.
///
/// Off until the person turns it on, which is also when it asks for the location. Only a rough area is sent, and
/// neither that nor the location is kept.
@MainActor
@Observable
final class WeatherStore: NSObject {
    static let shared = WeatherStore()

    private(set) var report: WeatherReport?
    /// Whether the person said no to sharing the location.
    private(set) var isRefused = false
    /// Whether the last try gave no weather: no location, no connection, or no airport near enough.
    private(set) var hasFailed = false
    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var askedAt = Date.distantPast
    @ObservationIgnored private var isWaiting = false

    /// Keeps no cookies and no history of what was looked up.
    private static let web = URLSession(configuration: .ephemeral)

    private var isOn: Bool { UserDefaults.standard.bool(forKey: Setting.showsWeather) }

    override private init() {
        super.init()
        manager.desiredAccuracy = kCLLocationAccuracyReduced
        manager.delegate = self
    }

    /// How long to wait before the next `refresh`. Without any weather yet, it tries again soon.
    var pause: Duration { isOn && !isRefused && report == nil ? .seconds(60) : .seconds(10 * 60) }

    /// Asks for permission the first time.
    func turnOn() {
        askedAt = .distantPast
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() } else { refresh() }
    }

    /// Never asks for permission. Airports report at most every half hour, so asking again sooner does nothing.
    func refresh() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-sampleWeather") {
            report = WeatherReport(kind: .rain, time: Date(), latitude: 51.45, longitude: 5.39)
            return
        }
        #endif
        isRefused = [.denied, .restricted].contains(manager.authorizationStatus)
        if !isOn || isRefused || report?.isCurrent(at: Date()) == false { report = nil }
        guard isOn, !isRefused, manager.authorizationStatus != .notDetermined, !isWaiting,
              Date().timeIntervalSince(askedAt) > 25 * 60 else { return }
        isWaiting = true
        manager.requestLocation()
    }

    /// Without a connection, the last report stays for as long as it is current.
    private func load(latitude: Double, longitude: Double) async {
        defer {
            isWaiting = false
            hasFailed = report == nil
        }
        guard let address = WeatherReport.address(latitude: latitude, longitude: longitude),
              let (data, response) = try? await Self.web.data(from: address),
              let status = (response as? HTTPURLResponse)?.statusCode, (200..<300).contains(status) else { return }
        askedAt = Date()
        guard isOn else { return }
        report = WeatherReport.nearest(in: data, latitude: latitude, longitude: longitude, now: Date())
    }
}

// Core Location calls these on the main thread, because the manager is made there.
extension WeatherStore: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated { refresh() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let place = locations.last?.coordinate else { return }
        let (latitude, longitude) = (place.latitude, place.longitude)
        MainActor.assumeIsolated { _ = Task { await load(latitude: latitude, longitude: longitude) } }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        MainActor.assumeIsolated {
            // An iPhone doesn't always find out in time where it is. Where it last was is near enough.
            if let place = self.manager.location?.coordinate {
                let (latitude, longitude) = (place.latitude, place.longitude)
                Task { await load(latitude: latitude, longitude: longitude) }
            } else {
                isWaiting = false
                hasFailed = report == nil
            }
        }
    }
}

/// The weather as one emoji.
struct WeatherIcon: View {
    let report: WeatherReport

    var body: some View {
        // The sun makes place for the moon at sunset, also when there is no new report.
        TimelineView(.everyMinute) { clock in
            Text(report.emoji(at: clock.date)).font(.title3)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Weather now: \(Text(name))"))
        .accessibilityIdentifier("weather")
    }

    private var name: LocalizedStringKey {
        switch report.kind {
        case .clear: "clear"
        case .mostlyClear: "mostly clear"
        case .partlyCloudy: "partly cloudy"
        case .mostlyCloudy: "mostly cloudy"
        case .cloudy: "cloudy"
        case .fog: "fog"
        case .rain: "rain"
        case .snow: "snow"
        case .thunder: "thunderstorm"
        }
    }
}
