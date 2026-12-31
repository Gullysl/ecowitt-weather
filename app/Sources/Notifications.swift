import BackgroundTasks
import Foundation
import UserNotifications

enum MorningSummary {
    static let enabledKey = "morningSummaryOn"
    static let hourKey = "morningSummaryHour"
    static let rainKey = "morningSummaryRain"
    static let frostKey = "morningSummaryFrost"
}

enum Notifier {
    static let refreshTaskID = "com.gullysl.ecowittweather.refresh"

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func send(_ events: [AlertEvent]) {
        guard !events.isEmpty else { return }
        let content = UNMutableNotificationContent()
        if events.count == 1, let e = events.first {
            content.title = e.kind.title
            content.body = e.message
        } else {
            content.title = "Weather update"
            content.body = events.map { "\($0.kind.title): \($0.message)" }.joined(separator: "\n")
        }
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
        for e in events { AlertStore.markFired(e.kind) }
    }

    static func sendTest() {
        let content = UNMutableNotificationContent()
        content.title = "Test alert"
        content.body = "Notifications are working."
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    /// Schedules one local notification for the next chosen morning, with today's outlook.
    /// The text is fixed when the app last refreshed, so it can be up to a day old if the app stays closed.
    static func updateMorningSummary(forecast: Forecast?, units: Units) {
        let defaults = UserDefaults.standard
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [morningID])
        guard defaults.bool(forKey: MorningSummary.enabledKey), let f = forecast, !f.hours.isEmpty else { return }
        let hour = defaults.object(forKey: MorningSummary.hourKey) as? Int ?? 7

        let content = UNMutableNotificationContent()
        content.title = "Today's weather"
        content.body = outlookText(f, units: units)
        content.sound = .default
        var comps = DateComponents()
        comps.hour = hour
        comps.minute = 0
        let request = UNNotificationRequest(
            identifier: morningID,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        )
        center.add(request)
    }

    /// Sends the outlook now, so the chosen options can be checked without waiting for the morning.
    static func sendPreview(forecast: Forecast?, units: Units) async {
        guard let f = forecast, !f.hours.isEmpty else { return }
        _ = await requestPermission()
        let content = UNMutableNotificationContent()
        content.title = "Today's weather (preview)"
        content.body = outlookText(f, units: units)
        content.sound = .default
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    /// The outlook text, built from the options chosen in Settings.
    static func outlookText(_ f: Forecast, units: Units) -> String {
        let defaults = UserDefaults.standard
        let includeRain = defaults.object(forKey: MorningSummary.rainKey) as? Bool ?? true
        let includeFrost = defaults.object(forKey: MorningSummary.frostKey) as? Bool ?? true
        let next24 = Array(f.hours.prefix(24))
        let temps = next24.map(\.temp)
        var text = "High \(units.tempC(temps.max())), low \(units.tempC(temps.min()))."
        if includeRain {
            if let window = Explainer.rainWindow(next24) {
                let wintry = next24.contains {
                    $0.target_ts >= window.start.target_ts && $0.target_ts <= window.end.target_ts
                        && $0.precip_prob >= 40 && ($0.condition == "snowy" || $0.condition == "snowy-rainy")
                }
                text += wintry
                    ? " Snow likely from \(clock(window.start.target_ts))."
                    : " Rain likely from \(clock(window.start.target_ts))."
            } else {
                text += " Dry for the day."
            }
        }
        if includeFrost, let coldest = temps.min(), coldest <= 2 {
            text += " Frost likely, down to \(units.tempC(coldest))."
        }
        return text
    }

    private static let morningID = "morning-summary"

    private static func clock(_ ts: Int) -> String {
        let f = DateFormatter()
        f.locale = AppLanguage.saved.locale
        f.timeStyle = .short
        f.dateStyle = .none
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }

    static func registerBackgroundTask() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: refreshTaskID, using: nil) { task in
            guard let refresh = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            runCheck(refresh)
        }
    }

    static func scheduleBackgroundCheck() {
        let request = BGAppRefreshTaskRequest(identifier: refreshTaskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 30 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    private static func runCheck(_ task: BGAppRefreshTask) {
        scheduleBackgroundCheck()
        let work = Task {
            let config = ServerConfig.load()
            guard config.isComplete else {
                task.setTaskCompleted(success: true)
                return
            }
            let client = APIClient(baseURL: config.baseURL, token: config.token)
            do {
                let current = try await client.current()
                let history = try? await client.history(.day)
                let forecast = try? await client.forecast()
                let events = AlertEngine.evaluate(current: current, history: history, forecast: forecast, settings: AlertStore.load())
                send(events)
                task.setTaskCompleted(success: true)
            } catch {
                task.setTaskCompleted(success: false)
            }
        }
        task.expirationHandler = { work.cancel() }
    }
}

struct ServerConfig {
    var baseURL: String
    var token: String

    var isComplete: Bool { !baseURL.isEmpty && !token.isEmpty }

    static func load() -> ServerConfig {
        // UI tests can inject a server without writing secrets into the app container.
        let env = ProcessInfo.processInfo.environment
        if let url = env["WEATHER_URL"], let token = env["WEATHER_TOKEN"], !url.isEmpty, !token.isEmpty {
            return ServerConfig(baseURL: url, token: token)
        }
        let d = UserDefaults.standard
        return ServerConfig(baseURL: d.string(forKey: "serverURL") ?? "", token: d.string(forKey: "token") ?? "")
    }
}

final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}
