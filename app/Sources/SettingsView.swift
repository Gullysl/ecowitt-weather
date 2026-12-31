import SwiftUI

struct SettingsView: View {
    @ObservedObject var store: WeatherStore
    @AppStorage("serverURL") private var serverURL = ""
    @AppStorage("token") private var token = ""
    @AppStorage(AppLanguage.storageKey) private var language = AppLanguage.system.rawValue
    @AppStorage(UnitKey.temp) private var tempUnit = TempUnit.fahrenheit.rawValue
    @AppStorage(UnitKey.pressure) private var pressureUnit = PressureUnit.inHg.rawValue
    @AppStorage(UnitKey.pressureReference) private var pressureReference = PressureReference.station.rawValue
    @AppStorage(UnitKey.wind) private var windUnit = WindUnit.mph.rawValue
    @AppStorage(UnitKey.rain) private var rainUnit = RainUnit.inches.rawValue
    @AppStorage(DisplayKey.windDirection) private var windDirection = "words"
    @AppStorage(MorningSummary.enabledKey) private var morningOn = false
    @AppStorage(MorningSummary.hourKey) private var morningHour = 7
    @AppStorage(MorningSummary.rainKey) private var morningRain = true
    @AppStorage(MorningSummary.frostKey) private var morningFrost = true
    @State private var previewSent = false
    @State private var checking = false
    @State private var status: ServerStatus?
    @State private var statusError: String?

    private func ago(_ seconds: Int?) -> String {
        guard let seconds else { return "—" }
        if seconds < 90 { return "\(seconds) s ago" }
        if seconds < 5400 { return "\(seconds / 60) min ago" }
        return "\(seconds / 3600) h ago"
    }

    private func bytes(_ n: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .file)
    }

    private func loadStatus() async {
        let config = ServerConfig.load()
        do {
            status = try await APIClient(baseURL: config.baseURL, token: config.token).status()
            statusError = nil
        } catch {
            statusError = "Couldn't reach the Pi."
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Language") {
                    Picker("Language", selection: $language) {
                        ForEach(AppLanguage.allCases) { option in
                            Text(option.title).tag(option.rawValue)
                        }
                    }
                }
                Section("Units") {
                    Picker("Temperature", selection: $tempUnit) {
                        ForEach(TempUnit.allCases) { Text($0.rawValue).tag($0.rawValue) }
                    }
                    Picker("Pressure", selection: $pressureUnit) {
                        ForEach(PressureUnit.allCases) { Text($0.rawValue).tag($0.rawValue) }
                    }
                    Picker("Pressure shows", selection: $pressureReference) {
                        ForEach(PressureReference.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    Text("Station pressure is the reading at your sensor. Sea level is adjusted so it can be compared with forecasts.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Picker("Wind", selection: $windUnit) {
                        ForEach(WindUnit.allCases) { Text($0.rawValue).tag($0.rawValue) }
                    }
                    Picker("Rain", selection: $rainUnit) {
                        ForEach(RainUnit.allCases) { Text($0.rawValue).tag($0.rawValue) }
                    }
                    Picker("Wind direction", selection: $windDirection) {
                        Text("Words (north-west)").tag("words")
                        Text("Short (NW)").tag("short")
                    }
                }

                Section {
                    TextField("https://weather.example.com", text: $serverURL)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                    SecureField("Access token", text: $token)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Test connection") {
                        Task {
                            checking = true
                            await store.refresh()
                            checking = false
                        }
                    }
                    if checking { ProgressView() }
                } header: {
                    Text("Server")
                } footer: {
                    Text(store.error ?? "Connected.")
                }

                Section {
                    Toggle("Daily outlook", isOn: $morningOn)
                        .onChange(of: morningOn) { on in
                            Task {
                                if on { _ = await Notifier.requestPermission() }
                                Notifier.updateMorningSummary(forecast: store.forecast, units: Units.saved())
                            }
                        }
                    if morningOn {
                        Picker("Send at", selection: $morningHour) {
                            ForEach(5..<12, id: \.self) { Text(String(format: "%02d:00", $0)).tag($0) }
                        }
                        .onChange(of: morningHour) { _ in
                            Notifier.updateMorningSummary(forecast: store.forecast, units: Units.saved())
                        }
                        Toggle("Include rain timing", isOn: $morningRain)
                            .onChange(of: morningRain) { _ in
                                Notifier.updateMorningSummary(forecast: store.forecast, units: Units.saved())
                            }
                        Toggle("Include frost warning", isOn: $morningFrost)
                            .onChange(of: morningFrost) { _ in
                                Notifier.updateMorningSummary(forecast: store.forecast, units: Units.saved())
                            }
                        Button(previewSent ? "Preview sent" : "Send a preview now") {
                            Task {
                                await Notifier.sendPreview(forecast: store.forecast, units: Units.saved())
                                previewSent = true
                            }
                        }
                        .disabled(store.forecast == nil)
                    }
                } header: {
                    Text("Daily outlook")
                } footer: {
                    Text("One notification each morning with the day's high and low, rain timing and any frost. It's worked out when the app last refreshed, so open the app now and then to keep it current.")
                }

                Section {
                    if let s = status {
                        LabeledContent("Last reading", value: ago(s.reading_age_s))
                        LabeledContent("Forecast", value: ago(s.forecast_age_s) + " issued")
                        LabeledContent("Readings logged", value: s.readings_total.formatted())
                        LabeledContent("Database", value: bytes(s.database_bytes))
                        LabeledContent("Pi disk free", value: "\(bytes(s.disk_free_bytes)) of \(bytes(s.disk_total_bytes))")
                        LabeledContent("Load", value: String(format: "%.2f", s.load_1m))
                        if let up = s.system_uptime_s {
                            LabeledContent("Pi uptime", value: "\(up / 86400) days")
                        }
                    } else if let statusError {
                        Text(statusError).font(.footnote).foregroundStyle(.secondary)
                    } else {
                        ProgressView()
                    }
                } header: {
                    Text("Server")
                } footer: {
                    Text("Read from the Raspberry Pi. A reading older than a few minutes means the logger has stopped.")
                }
                .task { await loadStatus() }

                Section {
                    if let update = store.update {
                        Button("Install version \(update.version)") { Updater.install(update) }
                    }
                    Button("Check for updates") { Task { await store.checkUpdate() } }
                } header: {
                    Text("Updates")
                } footer: {
                    Text("Updates open in TrollStore, which asks you to confirm the install. Your settings and alert rules are kept.")
                }

                Section("About") {
                    LabeledContent("Version", value: "\(Updater.installedVersion) (\(Updater.installedBuild))")
                    Text(L10n.tr("Forecast model: Local Weather Forecast by Leonard Pitzu and contributors (MIT)."))
                        .font(.footnote)
                    Link("Local Weather Forecast on GitHub",
                         destination: URL(string: "https://github.com/leonardpitzu/homeassistant_local_forecast")!)
                        .font(.footnote)
                    Text("Background checks run about every 30 minutes when iOS allows. Open the app for the latest readings.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
        }
    }
}
