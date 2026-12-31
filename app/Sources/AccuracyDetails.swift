import SwiftUI

/// Shared accuracy card contents used on both the Forecast tab and "How it was made".
struct AccuracyDetails: View {
    let a: Accuracy
    let units: Units

    private let bucketKeys = ["1-3h", "4-6h", "7-12h", "13-24h"]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(bucketKeys, id: \.self) { key in
                if let b = a.temperature[key] {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(L10n.tr("Temperature, %@ ahead", key))
                            Spacer()
                            Text(b.mae_c.map { "±" + tempError($0) } ?? L10n.tr("learning"))
                                .fontWeight(.semibold)
                                .foregroundStyle(b.mae_c == nil ? .white.opacity(0.6) : .white)
                        }
                        if let mae = b.mae_c, let base = b.persistence_mae_c {
                            Text(String(format: L10n.tr("Assuming “same as now” would be %@ · %d hours checked"), "±" + tempError(base), b.hours) + (mae > base ? " · " + L10n.tr("the model is behind") : ""))
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.7))
                        }
                        if let bench = b.benchmark_mae_c {
                            Text(L10n.tr("Open-Meteo benchmark: %@ · %lld hours", "±" + tempError(bench), b.benchmark_hours ?? 0))
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.7))
                        }
                    }
                    .font(.subheadline)
                }
            }

            if let mae = a.weighted(a.wind, \.mae_ms) {
                metricRow(L10n.tr("Wind speed, next 24 hours"),
                          value: windError(mae),
                          benchmark: a.weighted(a.wind, \.benchmark_mae_ms).map(windError))
            }
            if let mae = a.weighted(a.humidity, \.mae_pct) {
                metricRow(L10n.tr("Humidity, next 24 hours"),
                          value: "±" + String(format: "%.0f%%", mae),
                          benchmark: a.weighted(a.humidity, \.benchmark_mae_pct).map { "±" + String(format: "%.0f%%", $0) })
            }
            if let mae = a.weighted(a.pressure, \.mae_hpa) {
                metricRow(L10n.tr("Pressure, next 24 hours"),
                          value: pressureError(mae),
                          benchmark: a.weighted(a.pressure, \.benchmark_mae_hpa).map(pressureError))
            }
            if let d = a.daily, d.days_checked > 0, let hi = d.high_mae_c, let lo = d.low_mae_c {
                metricRow(L10n.tr("Daily high / low, %lld days", d.days_checked),
                          value: "±" + tempError(hi) + " / ±" + tempError(lo),
                          benchmark: nil)
            }
            if let ra = a.rain_amount, ra.hours > 0, let f = ra.forecast_mm, let m = ra.measured_mm {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(L10n.tr("Rain amount, %lld hours", ra.hours))
                        Spacer()
                        Text(L10n.tr("forecast %@ · measured %@",
                                     units.rainInches(f / 25.4), units.rainInches(m / 25.4)))
                            .fontWeight(.semibold)
                            .multilineTextAlignment(.trailing)
                    }
                    if let bench = ra.benchmark_mae_mm {
                        Text(L10n.tr("Open-Meteo benchmark: off by %@", units.rainInches(bench / 25.4)))
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.7))
                    }
                }
                .font(.subheadline)
            }

            Divider().overlay(Color.white.opacity(0.2))
            Text(L10n.tr("Rain"))
                .font(.subheadline.weight(.semibold))
            ForEach(["likely", "unlikely"], id: \.self) { key in
                if let b = a.rain[key] {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(L10n.tr(key == "likely" ? "Rain forecast 50% or more" : "Rain forecast under 50%"))
                            Spacer()
                            Text(b.rain_happened_pct.map { L10n.tr("rain fell %lld%% of the time", $0) } ?? "—")
                                .fontWeight(.semibold)
                        }
                        Text(L10n.tr("%lld hours checked", b.hours))
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    .font(.subheadline)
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
            if let cal = a.rain_calibration {
                Text(cal.active
                     ? L10n.tr("Rain probabilities are calibrated from %lld checked hours.", cal.hours_checked)
                     : L10n.tr("Rain calibration starts after %lld checked hours (%lld so far).", cal.hours_needed, cal.hours_checked))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
            }
            if let note = a.scored_note {
                Text(L10n.tr(note))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
            }
            if let provider = a.benchmark_provider {
                let scored = a.benchmark_scored_hours ?? 0
                let saved = a.benchmark_rows ?? 0
                Text(scored > 0
                     ? L10n.tr("External benchmark: %@ — %lld scored hours so far. Never used in the forecast.", provider, scored)
                     : L10n.tr("External benchmark: %@ — collecting data: %lld forecast hours saved, scoring starts as hours finish. Never used in the forecast.", provider, saved))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
            }
            Text(L10n.tr("Each score compares one forecast hour with the station's reading for that hour. Lower is better."))
                .font(.caption)
                .foregroundStyle(.white.opacity(0.7))
        }
        .foregroundStyle(.white)
    }

    private func metricRow(_ title: String, value: String, benchmark: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                Spacer(minLength: 12)
                Text(value).fontWeight(.semibold)
            }
            if let benchmark {
                Text(L10n.tr("Open-Meteo benchmark: %@", benchmark))
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .font(.subheadline)
    }

    private func tempError(_ celsius: Double) -> String {
        let value = units.temp == .fahrenheit ? celsius * 9 / 5 : celsius
        return String(format: "%.1f", value) + units.temp.rawValue
    }

    private func windError(_ ms: Double) -> String {
        let mph = ms * 2.23694
        return String(format: "±%.1f %@", units.wind.convert(mph), units.wind.rawValue)
    }

    private func pressureError(_ hpa: Double) -> String {
        let value = units.pressureValueFromSeaLevelHPa(hpa)
        return String(format: "±%.\(units.pressure.digits)f %@", value, units.pressure.rawValue)
    }
}
