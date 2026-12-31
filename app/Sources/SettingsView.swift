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
        if seconds < 90 { return L10n.tr("%lld s ago", seconds) }
        if seconds < 5400 { return L10n.tr("%lld min ago", seconds / 60) }
        return L10n.tr("%lld h ago", seconds / 3600)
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
            statusError = L10n.tr("Couldn't reach the Pi.")
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(L10n.tr("Language")) {
                    Picker(L10n.tr("Language"), selection: $language) {
                        ForEach(AppLanguage.allCases) { option in
                            Text(option.title).tag(option.rawValue)
                        }
                    }
                }
                Section(L10n.tr("Units")) {
                    Picker(L10n.tr("Temperature"), selection: $tempUnit) {
                        ForEach(TempUnit.allCases) { Text($0.rawValue).tag($0.rawValue) }
                    }
                    Picker(L10n.tr("Pressure"), selection: $pressureUnit) {
                        ForEach(PressureUnit.allCases) { Text($0.rawValue).tag($0.rawValue) }
                    }
                    Picker(L10n.tr("Pressure shows"), selection: $pressureReference) {
                        ForEach(PressureReference.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    Text(L10n.tr("Station pressure is the reading at your sensor. Sea level is adjusted so it can be compared with forecasts."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Picker(L10n.tr("Wind"), selection: $windUnit) {
                        ForEach(WindUnit.allCases) { Text($0.rawValue).tag($0.rawValue) }
                    }
                    Picker(L10n.tr("Rain"), selection: $rainUnit) {
                        ForEach(RainUnit.allCases) { Text($0.rawValue).tag($0.rawValue) }
                    }
                    Picker(L10n.tr("Wind direction"), selection: $windDirection) {
                        Text(L10n.tr("Words (north-west)")).tag("words")
                        Text(L10n.tr("Short (NW)")).tag("short")
                    }
                }

                Section {
                    TextField(L10n.tr("https://weather.example.com"), text: $serverURL)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                    SecureField(L10n.tr("Access token"), text: $token)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button(L10n.tr("Test connection")) {
                        Task {
                            checking = true
                            await store.refresh()
                            checking = false
                        }
                    }
                    if checking { ProgressView() }
                } header: {
                    Text(L10n.tr("Server"))
                } footer: {
                    Text(store.error ?? L10n.tr("Connected."))
                }

                Section {
                    Toggle(L10n.tr("Daily outlook"), isOn: $morningOn)
                        .onChange(of: morningOn) { on in
                            Task {
                                if on { _ = await Notifier.requestPermission() }
                                Notifier.updateMorningSummary(forecast: store.forecast, units: Units.saved())
                            }
                        }
                    if morningOn {
                        Picker(L10n.tr("Send at"), selection: $morningHour) {
                            ForEach(5..<12, id: \.self) { Text(String(format: "%02d:00", $0)).tag($0) }
                        }
                        .onChange(of: morningHour) { _ in
                            Notifier.updateMorningSummary(forecast: store.forecast, units: Units.saved())
                        }
                        Toggle(L10n.tr("Include rain timing"), isOn: $morningRain)
                            .onChange(of: morningRain) { _ in
                                Notifier.updateMorningSummary(forecast: store.forecast, units: Units.saved())
                            }
                        Toggle(L10n.tr("Include frost warning"), isOn: $morningFrost)
                            .onChange(of: morningFrost) { _ in
                                Notifier.updateMorningSummary(forecast: store.forecast, units: Units.saved())
                            }
                        Button(previewSent ? L10n.tr("Preview sent") : L10n.tr("Send a preview now")) {
                            Task {
                                await Notifier.sendPreview(forecast: store.forecast, units: Units.saved())
                                previewSent = true
                            }
                        }
                        .disabled(store.forecast == nil)
                    }
                } header: {
                    Text(L10n.tr("Daily outlook"))
                } footer: {
                    Text(L10n.tr("One notification each morning with the day's high and low, rain timing and any frost. It's worked out when the app last refreshed, so open the app now and then to keep it current."))
                }

                Section {
                    if let s = status {
                        LabeledContent(L10n.tr("Last reading"), value: ago(s.reading_age_s))
                        LabeledContent(L10n.tr("Forecast"), value: L10n.tr("%@ issued", ago(s.forecast_age_s)))
                        LabeledContent(L10n.tr("Readings logged"), value: s.readings_total.formatted())
                        LabeledContent(L10n.tr("Database"), value: bytes(s.database_bytes))
                        LabeledContent(L10n.tr("Pi disk free"), value: L10n.tr("%@ of %@", bytes(s.disk_free_bytes), bytes(s.disk_total_bytes)))
                        LabeledContent(L10n.tr("Load"), value: String(format: "%.2f", s.load_1m))
                        if let up = s.system_uptime_s {
                            LabeledContent(L10n.tr("Pi uptime"), value: L10n.tr("%lld days", up / 86400))
                        }
                    } else if let statusError {
                        Text(statusError).font(.footnote).foregroundStyle(.secondary)
                    } else {
                        ProgressView()
                    }
                } header: {
                    Text(L10n.tr("Server"))
                } footer: {
                    Text(L10n.tr("Read from the Raspberry Pi. A reading older than a few minutes means the logger has stopped."))
                }
                .task { await loadStatus() }

                Section {
                    if let update = store.update {
                        Button(L10n.tr("Install version %@", update.version)) { Updater.install(update) }
                    }
                    Button(L10n.tr("Check for updates")) { Task { await store.checkUpdate() } }
                } header: {
                    Text(L10n.tr("Updates"))
                } footer: {
                    Text(L10n.tr("Updates open in TrollStore, which asks you to confirm the install. Your settings and alert rules are kept."))
                }

                Section(L10n.tr("About")) {
                    LabeledContent(L10n.tr("Version"), value: "\(Updater.installedVersion) (\(Updater.installedBuild))")
                    Text(L10n.tr("Forecast model: Local Weather Forecast by Leonard Pitzu and contributors (MIT)."))
                        .font(.footnote)
                    Link(L10n.tr("Local Weather Forecast on GitHub"), destination: URL(string: "https://github.com/leonardpitzu/homeassistant_local_forecast")!)
                        .font(.footnote)
                    Text(L10n.tr("Background checks run about every 30 minutes when iOS allows. Open the app for the latest readings."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(L10n.tr("Settings"))
        }
    }
}
