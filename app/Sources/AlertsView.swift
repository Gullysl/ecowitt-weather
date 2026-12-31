import SwiftUI

struct AlertsView: View {
    @AppStorage(UnitKey.temp) private var tempUnit = TempUnit.fahrenheit.rawValue
    @AppStorage(UnitKey.pressure) private var pressureUnit = PressureUnit.inHg.rawValue
    @AppStorage(UnitKey.wind) private var windUnit = WindUnit.mph.rawValue
    @AppStorage(UnitKey.rain) private var rainUnit = RainUnit.inches.rawValue

    @State private var settings: AlertSettings = AlertStore.load()
    @State private var permission: Bool?
    @State private var showReset = false

    private var units: Units {
        Units(temp: tempUnit, pressure: pressureUnit, wind: windUnit, rain: rainUnit)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach($settings.rules) { $rule in
                        ruleRow($rule)
                    }
                } header: {
                    Text(L10n.tr("Alerts"))
                } footer: {
                    Text(L10n.tr("Each alert fires at most once per cooldown period, so you won't be flooded. Frost and snow alerts always get through quiet hours."))
                }

                Section {
                    Toggle(L10n.tr("Quiet hours"), isOn: $settings.quiet.enabled)
                    if settings.quiet.enabled {
                        Picker(L10n.tr("From"), selection: $settings.quiet.startHour) {
                            ForEach(0..<24, id: \.self) { Text(hour($0)).tag($0) }
                        }
                        Picker(L10n.tr("Until"), selection: $settings.quiet.endHour) {
                            ForEach(0..<24, id: \.self) { Text(hour($0)).tag($0) }
                        }
                    }
                } header: {
                    Text(L10n.tr("Quiet hours"))
                } footer: {
                    Text(L10n.tr("Non-urgent alerts are held back during quiet hours."))
                }

                Section {
                    Button(L10n.tr("Reset alerts to defaults")) { showReset = true }
                } footer: {
                    Text(defaultsSummary)
                }

                Section {
                    Button(L10n.tr("Allow notifications")) {
                        Task { permission = await Notifier.requestPermission() }
                    }
                    Button(L10n.tr("Send test notification")) { Notifier.sendTest() }
                    if let permission {
                        Text(permission ? "Notifications are allowed." : "Notifications are blocked. Turn them on in Settings › Notifications.")
                            .font(.footnote)
                            .foregroundStyle(permission ? Color.secondary : Color.orange)
                    }
                }
            }
            .navigationTitle(L10n.tr("Alerts"))
            .onChange(of: settings) { AlertStore.save($0) }
            .confirmationDialog(L10n.tr("Reset all alerts to the recommended defaults?"), isPresented: $showReset, titleVisibility: .visible) {
                Button(L10n.tr("Reset to defaults"), role: .destructive) {
                    settings = .default
                    AlertStore.save(settings)
                }
                Button(L10n.tr("Cancel"), role: .cancel) {}
            }
        }
    }

    private var defaultsSummary: String {
        let defaults = AlertSettings.default
        let parts = defaults.rules.compactMap { rule -> String? in
            guard rule.kind.thresholdUnit != .none else { return nil }
            return "\(rule.kind.title) \(thresholdLabel(rule.kind, rule.threshold))"
        }
        return "Recommended defaults: " + parts.joined(separator: ", ") + ". Rain imminent warns you in the hour before rain arrives, but not once it has started."
    }

    @ViewBuilder
    private func ruleRow(_ rule: Binding<AlertRule>) -> some View {
        let kind = rule.wrappedValue.kind
        Toggle(isOn: rule.enabled) {
            Label(kind.title, systemImage: kind.icon)
        }
        if rule.wrappedValue.enabled && kind.thresholdUnit != .none {
            HStack {
                Text(L10n.tr("Threshold"))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(thresholdLabel(kind, rule.wrappedValue.threshold))
                    .fontWeight(.semibold)
                Stepper("", onIncrement: { adjust(rule, kind, +1) }, onDecrement: { adjust(rule, kind, -1) })
                    .labelsHidden()
            }
        }
        if rule.wrappedValue.enabled {
            Picker(L10n.tr("Cooldown"), selection: rule.cooldownHours) {
                Text(L10n.tr("1 hour")).tag(1)
                Text(L10n.tr("3 hours")).tag(3)
                Text(L10n.tr("6 hours")).tag(6)
                Text(L10n.tr("12 hours")).tag(12)
                Text(L10n.tr("24 hours")).tag(24)
            }
            .font(.subheadline)
        }
    }

    private func step(_ kind: AlertKind) -> Double {
        switch kind.thresholdUnit {
        case .temperature: return 1
        case .wind: return 1
        case .rain: return 0.05
        case .pressure: return 0.05
        case .percent: return 5
        case .minutes: return 5
        case .volts: return 0.1
        case .none: return 0
        }
    }

    private func adjust(_ rule: Binding<AlertRule>, _ kind: AlertKind, _ direction: Double) {
        let s = step(kind)
        var displayed = toDisplay(kind, rule.wrappedValue.threshold)
        displayed += direction * s
        rule.wrappedValue.threshold = toCanonical(kind, displayed)
    }

    /// Stored thresholds are canonical (°C, mph, in/h, inHg, %, minutes); shown in the chosen units.
    private func toDisplay(_ kind: AlertKind, _ v: Double) -> Double {
        switch kind.thresholdUnit {
        case .temperature: return units.tempDisplay(celsius: v)
        case .wind: return units.wind.convert(v)
        case .rain: return units.rain.convert(v)
        case .pressure: return units.pressure.convert(v)
        case .percent, .minutes, .volts, .none: return v
        }
    }

    private func toCanonical(_ kind: AlertKind, _ v: Double) -> Double {
        switch kind.thresholdUnit {
        case .temperature: return tempUnit == TempUnit.fahrenheit.rawValue ? (v - 32) * 5 / 9 : v
        case .wind: return v / windFactor
        case .rain: return v / rainFactor
        case .pressure: return pressureUnit == PressureUnit.hPa.rawValue ? v / 33.8639 : v
        case .percent, .minutes, .volts, .none: return max(0, v)
        }
    }

    private var windFactor: Double {
        switch WindUnit(rawValue: windUnit) ?? .mph {
        case .mph: return 1
        case .kmh: return 1.60934
        case .ms: return 0.44704
        }
    }

    private var rainFactor: Double {
        (RainUnit(rawValue: rainUnit) ?? .inches) == .inches ? 1 : 25.4
    }

    private func thresholdLabel(_ kind: AlertKind, _ v: Double) -> String {
        let d = toDisplay(kind, v)
        switch kind.thresholdUnit {
        case .temperature: return String(format: "%.0f%@", d, tempUnit)
        case .wind: return String(format: "%.0f %@", d, windUnit)
        case .rain: return String(format: "%.\(rainFactor == 1 ? 2 : 1) %@", d, rainUnit)
        case .pressure: return String(format: "%.\(pressureUnit == PressureUnit.hPa.rawValue ? 1 : 2) %@", d, pressureUnit)
        case .percent: return String(format: "%.0f%%", d)
        case .minutes: return String(format: "%.0f min", d)
        case .volts: return String(format: "%.2f V", d)
        case .none: return ""
        }
    }

    private func hour(_ h: Int) -> String {
        String(format: "%02d:00", h)
    }
}
