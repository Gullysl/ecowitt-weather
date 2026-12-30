import SwiftUI

/// Shows how today's forecast was worked out: the inputs, what the station has learned,
/// the correction applied to each hour, and how accurate recent forecasts have been.
struct HowForecastView: View {
    var condition: String = "partlycloudy"
    @State private var explain: Explain?
    @State private var failed = false
    @AppStorage(UnitKey.pressureReference) private var pressureReference = PressureReference.station.rawValue
    @AppStorage(UnitKey.pressure) private var pressureUnit = PressureUnit.inHg.rawValue
    private var units: Units { Units.saved() }

    var body: some View {
        WeatherPage(title: L10n.tr("How it was made"), condition: condition, onRefresh: { await load() }) {
            if let e = explain {
                inputsCard(e.inputs)
                learningCard(e.learning)
                hoursCard(e.hours)
                accuracyCard(e.accuracy)
                methodCard(e.method)
            } else {
                Card {
                    VStack(spacing: 10) {
                        if failed {
                            Text(L10n.tr("Couldn't load the forecast details. Pull down to try again."))
                                .font(.subheadline)
                                .multilineTextAlignment(.center)
                        } else {
                            ProgressView().tint(.white)
                        }
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                }
                .padding(.top, 40)
            }
        }
        .task { await load() }
    }

    private func load() async {
        let config = ServerConfig.load()
        guard config.isComplete else {
            failed = true
            return
        }
        do {
            explain = try await APIClient(baseURL: config.baseURL, token: config.token).explain()
            failed = false
        } catch {
            failed = explain == nil
        }
    }

    // MARK: - Cards

    private func inputsCard(_ i: ExplainInputs?) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                sectionLabel(L10n.tr("Right now"), icon: "sensor.fill")
                if let i {
                    row(L10n.tr("Temperature"), units.tempC(i.temp_c))
                    row(L10n.tr("Feels like"), units.tempC(i.feels_c))
                    row(L10n.tr("Dew point"), units.tempC(i.dew_point_c))
                    row(L10n.tr("Humidity"), i.humidity.map { "\(Int($0.rounded()))%" } ?? "—")
                    row(L10n.tr("Pressure"), units.pressureInHg(i.pressure_inhg))
                    row(L10n.tr("Pressure, last 3 hours"), pressureChange(i.pressure_change_3h_inhg))
                    row(L10n.tr("Wind"), units.windMph(i.wind_mph))
                    row(L10n.tr("Gusts"), units.windMph(i.gust_mph))
                    row(L10n.tr("Sunlight"), i.solar_wm2.map { "\(Int($0.rounded())) W/m²" } ?? "—")
                    row(L10n.tr("Rain rate"), units.rainInches(i.rain_rate_inhr, perHour: true))
                    Text(i.reading_age_s < 120
                         ? L10n.tr("Reading from the last couple of minutes.")
                         : L10n.tr("Last reading %lld min ago.", i.reading_age_s / 60))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                } else {
                    Text(L10n.tr("No readings yet.")).font(.subheadline)
                }
            }
            .foregroundStyle(.white)
        }
    }

    private func learningCard(_ l: ExplainLearning?) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                sectionLabel(L10n.tr("What the station has learned"), icon: "brain")
                if let l {
                    Text(l.temperature_verified_hours < l.settles_after_hours
                         ? L10n.tr("Still learning fast: %lld of %lld checked hours. Corrections move quicker until this reaches %lld.",
                                   l.temperature_verified_hours, l.settles_after_hours, l.settles_after_hours)
                         : L10n.tr("Settled: corrections now move at the slow, long-term rate."))
                        .font(.footnote)
                    row(L10n.tr("Learning rate now"),
                        L10n.tr("%.2f (settles at %.2f)", l.rate_now, l.rate_settled))
                    row(L10n.tr("Checked forecast hours"), "\(l.verified_hours)")
                    ForEach(Array(zip(l.bucket_names, l.bucket_average_c)), id: \.0) { name, average in
                        row(L10n.tr("Average correction, %@", name), delta(average))
                    }
                    Text(L10n.tr("Each correction is capped at ±%lld %@ and learned separately for each %lld-hour part of the day.",
                                 Int(l.max_shift_c), units.temp == .fahrenheit ? "°F" : "°C", l.part_hours))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                } else {
                    Text(L10n.tr("Not available yet.")).font(.subheadline)
                }
            }
            .foregroundStyle(.white)
        }
    }

    private func hoursCard(_ hours: [ExplainHour]) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                sectionLabel(L10n.tr("Hour by hour"), icon: "clock")
                HStack {
                    Text(L10n.tr("Time")).frame(width: 56, alignment: .leading)
                    Text(L10n.tr("Model")).frame(maxWidth: .infinity, alignment: .trailing)
                    Text(L10n.tr("Correction")).frame(maxWidth: .infinity, alignment: .trailing)
                    Text(L10n.tr("Shown")).frame(maxWidth: .infinity, alignment: .trailing)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.75))
                ForEach(hours.prefix(24)) { h in
                    HStack {
                        Text(clock(h.target_ts)).frame(width: 56, alignment: .leading)
                        Text(units.tempC(h.raw_temp)).frame(maxWidth: .infinity, alignment: .trailing)
                        Text(delta(h.correction)).frame(maxWidth: .infinity, alignment: .trailing)
                        Text(units.tempC(h.temp)).frame(maxWidth: .infinity, alignment: .trailing).fontWeight(.semibold)
                    }
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.white)
                }
                Text(L10n.tr("Model is the forecast before the station's own correction (already weighted toward the current reading in the first 24 hours). Correction is what the station adds from its own history. Shown is the forecast you see."))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
    }

    private func accuracyCard(_ a: Accuracy) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                sectionLabel(L10n.tr("How accurate it has been"), icon: "checkmark.seal")
                ForEach([("1-3h", "1–3 h"), ("4-6h", "4–6 h"), ("7-12h", "7–12 h"), ("13-24h", "13–24 h")], id: \.0) { key, label in
                    if let b = a.temperature[key] {
                        VStack(alignment: .leading, spacing: 2) {
                            row(L10n.tr("Temperature, %@", label),
                                b.mae_c.map { L10n.tr("off by %@", magnitude($0)) } ?? "—")
                            Text(b.persistence_mae_c.map {
                                L10n.tr("“Same as now” is off by %@  ·  %lld hours checked", magnitude($0), b.hours)
                            } ?? L10n.tr("%lld hours checked", b.hours))
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.7))
                        }
                    }
                }
                Divider().overlay(Color.white.opacity(0.2))
                Text(L10n.tr("Rain"))
                    .font(.subheadline.weight(.semibold))
                ForEach(["likely", "unlikely"], id: \.self) { key in
                    if let b = a.rain[key] {
                        VStack(alignment: .leading, spacing: 2) {
                            row(L10n.tr(key == "likely" ? "Rain forecast 50% or more" : "Rain forecast under 50%"),
                                b.rain_happened_pct.map { L10n.tr("rain fell %lld%% of the time", $0) } ?? "—")
                            Text(L10n.tr("%lld hours checked", b.hours))
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.7))
                        }
                    }
                }
                Text(L10n.tr("An hour counts as wet when at least 0.2 mm of rain falls in it. A good rain forecast should show a much higher wet rate for “likely” hours than “unlikely” hours."))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.8))
                if let verdict = a.rainVerdict {
                    Text(L10n.tr(verdict))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.9))
                }
                if let note = a.scored_note {
                    Text(L10n.tr(note))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                }
                Text(L10n.tr("Each score compares one forecast hour with the station's reading for that hour. Lower is better."))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
            }
            .foregroundStyle(.white)
        }
    }

    private func methodCard(_ lines: [String]) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                sectionLabel(L10n.tr("How it works"), icon: "list.number")
                ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                    HStack(alignment: .top, spacing: 10) {
                        Text("\(index + 1).").font(.footnote.weight(.semibold)).frame(width: 22, alignment: .leading)
                        Text(L10n.tr(line)).font(.footnote)
                    }
                    .foregroundStyle(.white.opacity(0.9))
                }
            }
            .foregroundStyle(.white)
        }
    }

    // MARK: - Helpers

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).font(.subheadline)
            Spacer(minLength: 12)
            Text(value).font(.subheadline.weight(.semibold)).multilineTextAlignment(.trailing)
        }
    }

    private func sectionLabel(_ text: String, icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(.headline)
            .foregroundStyle(.white)
    }

    /// A signed change in the user's temperature unit (deltas scale without the 32° offset).
    private func delta(_ celsius: Double?) -> String {
        guard let celsius else { return "—" }
        let fahrenheit = units.temp == .fahrenheit
        let value = fahrenheit ? celsius * 9 / 5 : celsius
        return String(format: "%+.1f", value) + (fahrenheit ? "°F" : "°C")
    }

    private func magnitude(_ celsius: Double) -> String {
        let fahrenheit = units.temp == .fahrenheit
        let value = fahrenheit ? celsius * 9 / 5 : celsius
        return String(format: "%.1f", value) + (fahrenheit ? "°F" : "°C")
    }

    private func pressureChange(_ inHg: Double?) -> String {
        guard let inHg else { return "—" }
        let v = units.pressureValueFromSeaLevel(inHg)
        return String(format: "%+.\(units.pressure.digits)f %@", v, units.pressure.rawValue)
    }

    private func clock(_ ts: Int) -> String {
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }
}
