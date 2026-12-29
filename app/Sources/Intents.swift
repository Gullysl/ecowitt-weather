import AppIntents

struct CurrentTemperatureIntent: AppIntent {
    static var title: LocalizedStringResource = "Temperature at home"
    static var description = IntentDescription("Tells you the temperature at home from your station.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let config = ServerConfig.load()
        let current = try await APIClient(baseURL: config.baseURL, token: config.token).current()
        let units = Units.saved()
        return .result(dialog: "It's \(units.tempF(current.temp_out_f)) at home, and feels like \(units.tempF(current.feels_f)).")
    }
}

struct WeatherSummaryIntent: AppIntent {
    static var title: LocalizedStringResource = "Weather summary"
    static var description = IntentDescription("Tells you what the weather is like at home.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let config = ServerConfig.load()
        let current = try await APIClient(baseURL: config.baseURL, token: config.token).current()
        return .result(dialog: "\(Explainer.summary(current, units: Units.saved()))")
    }
}

struct WeatherShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CurrentTemperatureIntent(),
            phrases: ["What's the temperature in \(.applicationName)", "Temperature at home in \(.applicationName)"],
            shortTitle: "Temperature",
            systemImageName: "thermometer.medium"
        )
        AppShortcut(
            intent: WeatherSummaryIntent(),
            phrases: ["How's the weather in \(.applicationName)", "Weather summary in \(.applicationName)"],
            shortTitle: "Weather summary",
            systemImageName: "cloud.sun.fill"
        )
    }
}
