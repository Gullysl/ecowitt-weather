import AppIntents

enum IntentMessages {
    static let notConfigured: IntentDialog = "Open Weather and add your station server in Settings first."
    static let unreachable: IntentDialog = "I couldn't reach your weather station just now. Try again in a minute."
}

struct CurrentTemperatureIntent: AppIntent {
    static var title: LocalizedStringResource = "Temperature at home"
    static var description = IntentDescription("Tells you the temperature at home from your station.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let config = ServerConfig.load()
        guard config.isComplete else { return .result(dialog: IntentMessages.notConfigured) }
        do {
            let current = try await APIClient(baseURL: config.baseURL, token: config.token).current()
            let units = Units.saved()
            return .result(dialog: "It's \(units.tempF(current.temp_out_f)) at home, and feels like \(units.tempF(current.feels_f)).")
        } catch {
            return .result(dialog: IntentMessages.unreachable)
        }
    }
}

struct WeatherSummaryIntent: AppIntent {
    static var title: LocalizedStringResource = "Weather summary"
    static var description = IntentDescription("Tells you what the weather is like at home.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let config = ServerConfig.load()
        guard config.isComplete else { return .result(dialog: IntentMessages.notConfigured) }
        do {
            let current = try await APIClient(baseURL: config.baseURL, token: config.token).current()
            return .result(dialog: "\(Explainer.summary(current, units: Units.saved()))")
        } catch {
            return .result(dialog: IntentMessages.unreachable)
        }
    }
}

struct WeatherShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CurrentTemperatureIntent(),
            phrases: ["Ask \(.applicationName) for the temperature at home", "Ask \(.applicationName) what it's like at home"],
            shortTitle: "Temperature",
            systemImageName: "thermometer.medium"
        )
        AppShortcut(
            intent: WeatherSummaryIntent(),
            phrases: ["Ask \(.applicationName) for a weather summary", "Ask \(.applicationName) how the weather is at home"],
            shortTitle: "Weather summary",
            systemImageName: "cloud.sun.fill"
        )
    }
}
