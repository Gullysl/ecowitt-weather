import Foundation
import SwiftUI

@MainActor
final class WeatherStore: ObservableObject {
    @Published var current: Current? = nil
    @Published var history: History? = nil
    @Published var forecast: Forecast? = nil
    @Published var accuracy: Accuracy? = nil
    @Published var verify: Verify? = nil
    @Published var stats: StationStats? = nil
    @Published var update: AppManifest? = nil
    @Published var error: String? = nil
    @Published var lastUpdated: Date? = nil
    @Published var range: HistoryRange = .day

    private var refreshTask: Task<Void, Never>?
    @Published private(set) var recentHistory: History?
    private var currentFresh = false

    var currentCondition: String {
        CurrentWeather.condition(current: current, forecast: forecast)
    }

    var skyCondition: String { currentCondition }

    init() {
        current = Self.cached(Current.self, "cache.current")
        UserDefaults.standard.set(current?.rain_rate ?? 0, forKey: "currentRainRate")
        forecast = Self.cached(Forecast.self, "cache.forecast")
        stats = Self.cached(StationStats.self, "cache.stats")
        accuracy = Self.cached(Accuracy.self, "cache.accuracy")
    }

    private var client: APIClient {
        let c = ServerConfig.load()
        return APIClient(baseURL: c.baseURL, token: c.token)
    }

    /// Runs the refresh detached from the caller's task so a cancelled pull gesture or a
    /// disappearing view can never abort requests halfway and surface a bogus error.
    func refresh(light: Bool = false) async {
        if let existing = refreshTask {
            await existing.value
            if light { return }
        }
        let task = Task { await self.performRefresh(light: light) }
        refreshTask = task
        await task.value
        refreshTask = nil
    }

    private func performRefresh(light: Bool = false) async {
        currentFresh = false
        if light {
            // Between full refreshes, keep the live reading and last-24h rain/alerts current.
            async let a: Void = loadCurrent()
            async let c: Void = loadRecentHistory()
            _ = await (a, c)
            WidgetBridge.publish(current: current, forecast: forecast, stats: stats)
            if currentFresh { evaluateAlerts() }
            if error == nil { lastUpdated = Date() }
            return
        }
        // All independent: run them together so the screen updates as soon as the first reply arrives.
        async let a: Void = loadCurrent()
        async let b: Void = loadHistory()
        async let c: Void = loadRecentHistory()
        async let d: Void = loadForecast()
        async let e: Void = loadAccuracy()
        async let f: Void = loadVerify()
        async let g: Void = loadStats()
        async let h: Void = loadLocation()
        _ = await (a, b, c, d, e, f, g, h)
        WidgetBridge.publish(current: current, forecast: forecast, stats: stats)
        if currentFresh {
            Notifier.updateMorningSummary(forecast: forecast, units: Units.saved())
        }
        // Only judge alerts (especially station offline) on a reading fetched just now.
        // A cached reading plus a phone-offline error must not look like a dead station.
        if currentFresh {
            evaluateAlerts()
        }
        if error == nil {
            lastUpdated = Date()
        }
    }

    func loadCurrent() async {
        do {
            let value = try await attempt { try await self.client.current() }
            current = value
            currentFresh = true
            UserDefaults.standard.set(value.rain_rate ?? 0, forKey: "currentRainRate")
            if let factor = value.qnh_factor { PressureSettings.save(qnhFactor: factor) }
            Self.store(value, "cache.current")
            error = nil
        } catch APIError.cancelled {
        } catch {
            self.error = message(for: error, hasData: current != nil)
        }
    }

    func loadHistory() async {
        let requested = range
        do {
            let value = try await attempt { try await self.client.history(requested) }
            if range == requested { history = value }
        } catch APIError.cancelled {
        } catch {
            if history == nil && self.error == nil {
                self.error = message(for: error, hasData: false)
            }
        }
    }

    /// Always the last 24 hours at 5-minute resolution, independent of the History tab's range,
    /// so rain-start and pressure-drop alerts see consistent recent data.
    private func loadRecentHistory() async {
        do {
            recentHistory = try await attempt { try await self.client.history(.day) }
        } catch {
        }
    }

    func loadForecast() async {
        do {
            let value = try await attempt { try await self.client.forecast() }
            forecast = value
            Self.store(value, "cache.forecast")
        } catch APIError.cancelled {
        } catch {
            if forecast == nil && self.error == nil {
                self.error = message(for: error, hasData: false)
            }
        }
    }

    func loadAccuracy() async {
        do {
            let value = try await attempt { try await self.client.accuracy() }
            accuracy = value
            Self.store(value, "cache.accuracy")
        } catch {
        }
    }

    func loadVerify() async {
        do {
            verify = try await attempt { try await self.client.verify(hours: 24) }
        } catch {
        }
    }

    /// The station's position, used for sunrise, sunset and day/night.
    func loadLocation() async {
        do {
            let value = try await attempt { try await self.client.status() }
            let defaults = UserDefaults.standard
            if let lat = value.latitude, let lon = value.longitude {
                defaults.set(lat, forKey: "stationLatitude")
                defaults.set(lon, forKey: "stationLongitude")
            }
            if let factor = value.qnh_factor { PressureSettings.save(qnhFactor: factor) }
        } catch {
        }
    }

    func loadStats() async {
        do {
            let value = try await attempt { try await self.client.stationStats() }
            stats = value
            Self.store(value, "cache.stats")
        } catch APIError.cancelled {
        } catch {
            if stats == nil && self.error == nil {
                self.error = message(for: error, hasData: false)
            }
        }
    }

    func checkUpdate() async {
        guard let m = try? await client.manifest(), m.build > Updater.installedBuild else {
            update = nil
            return
        }
        update = m
    }

    func setRange(_ r: HistoryRange) async {
        range = r
        await loadHistory()
    }

    /// One quick retry for dropped connections. Cancellation is passed through without retrying.
    private func attempt<T>(_ operation: () async throws -> T) async throws -> T {
        do {
            return try await operation()
        } catch APIError.cancelled {
            throw APIError.cancelled
        } catch {
            if Task.isCancelled { throw APIError.cancelled }
            try? await Task.sleep(nanoseconds: 700_000_000)
            if Task.isCancelled { throw APIError.cancelled }
            return try await operation()
        }
    }

    private func message(for error: Error, hasData: Bool) -> String {
        switch error {
        case APIError.notConfigured:
            return L10n.tr("Set your server address and token in Settings.")
        case APIError.badStatus(let code):
            return L10n.tr("Server returned %lld.", code)
        default:
            return hasData ? L10n.tr("Can't reach the server. Showing the last update.") : L10n.tr("Can't reach the server. Pull down to try again.")
        }
    }

    private static func store<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private static func cached<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private func evaluateAlerts() {
        guard let current else { return }
        let events = AlertEngine.evaluate(current: current, history: recentHistory ?? history, forecast: forecast, settings: AlertStore.load())
        Notifier.send(events)
    }
}
