import SwiftUI

struct NowView: View {
    @ObservedObject var store: WeatherStore
    @AppStorage(UnitKey.temp) private var tempUnit = TempUnit.fahrenheit.rawValue
    @AppStorage(UnitKey.pressure) private var pressureUnit = PressureUnit.inHg.rawValue
    @AppStorage(UnitKey.wind) private var windUnit = WindUnit.mph.rawValue
    @AppStorage(UnitKey.rain) private var rainUnit = RainUnit.inches.rawValue

    private var units: Units { Units(temp: tempUnit, pressure: pressureUnit, wind: windUnit, rain: rainUnit) }
    @AppStorage(DisplayKey.windDirection) private var windDirection = "words"

    private var condition: String { store.currentCondition }
    @AppStorage(UnitKey.pressureReference) private var pressureReference = PressureReference.station.rawValue

    var body: some View {
        NavigationStack {
            WeatherPage(title: "Home", condition: store.skyCondition, isRoot: true, onRefresh: { await store.refresh() }) {
                if let update = store.update {
                    updateBanner(update)
                }
                if let error = store.error {
                    HStack(spacing: 8) {
                        Image(systemName: "wifi.exclamationmark")
                        Text(error)
                    }
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)
                }
                if let c = store.current {
                    hero(c)
                    overall(c)
                    patterns(c)
                    sunCard()
                    tiles(c)
                    stationCard(c)
                    statusLine(c)
                } else {
                    ProgressView().tint(.white).padding(.top, 60)
                }
            }
        }
    }

    @ViewBuilder
    private func stationCard(_ c: Current) -> some View {
        let stats = store.stats
        let console = c.battery_console ?? stats?.battery_console
        let array = c.battery_array ?? stats?.battery_array
        let consoleText = Self.consoleBattery(console)
        let arrayText = Self.arrayBattery(array)
        NavigationLink(destination: StationView(condition: store.skyCondition)) {
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        sectionLabel("Station", icon: "sensor.tag.radiowaves.forward.fill")
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    HStack(alignment: .top, spacing: 16) {
                        batteryCell(consoleText.1, L10n.tr("Console battery"), consoleText.0)
                        batteryCell(arrayText.1, L10n.tr("Outdoor array"), arrayText.0)
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }

    private static func consoleBattery(_ v: Double?) -> (String, String) {
        guard let v else { return (L10n.tr("No reading"), "battery.0") }
        let state = v >= 4.3 ? L10n.tr("Good") : (v >= 4.0 ? L10n.tr("Getting low") : L10n.tr("Low"))
        let status = String(format: "%.2f V · ", v) + state
        let icon = v >= 4.3 ? "battery.100" : (v >= 4.0 ? "battery.50" : "battery.25")
        return (status, icon)
    }

    private static func arrayBattery(_ v: Double?) -> (String, String) {
        guard let v else { return (L10n.tr("No reading"), "battery.0") }
        return (v == 0 ? L10n.tr("OK") : L10n.tr("Low, replace batteries"), v == 0 ? "battery.100" : "battery.25")
    }

    private func batteryCell(_ icon: String, _ title: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
                Text(value)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func hero(_ c: Current) -> some View {
        let day = store.forecast?.days.first
        return NavigationLink(destination: MetricDetailView(kind: .temperature, store: store)) {
        VStack(spacing: 4) {
            Image(systemName: Condition.symbol(condition))
                .font(.system(size: 48))
                .symbolRenderingMode(.multicolor)
            Text(units.tempF(c.temp_out_f))
                .font(.system(size: 96, weight: .thin))
            Text(Condition.label(condition))
                .font(.title3.weight(.medium))
            Text(L10n.tr("H:%@  L:%@", units.tempC(day?.tmax), units.tempC(day?.tmin)))
                .font(.body.weight(.semibold))
                .opacity(day == nil ? 0 : 1)
            Text(L10n.tr("Feels like %@", units.tempF(c.feels_f)))
                .font(.subheadline)
                .opacity(0.8)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
        }
        .buttonStyle(.plain)
    }

    private func overall(_ c: Current) -> some View {
        Text(Explainer.summary(c, units: units))
            .font(.title2.weight(.medium))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }

    @ViewBuilder
    private func patterns(_ c: Current) -> some View {
        let items = Explainer.patterns(c, history: store.recentHistory, forecast: store.forecast, units: units)
        if !items.isEmpty {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                sectionLabel("What's happening", icon: "sparkles")
                let shown = Array(items.prefix(3))
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, p in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: p.icon)
                            .font(.title3)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(p.title).font(.subheadline.weight(.semibold))
                            Text(p.explanation).font(.footnote).foregroundStyle(.white.opacity(0.8))
                        }
                    }
                    .foregroundStyle(.white)
                    if index < shown.count - 1 {
                        Divider().overlay(Color.white.opacity(0.2))
                    }
                }
            }
        }
        }
    }

    private func sunCard() -> some View {
        let times = Sun.riseAndSet(on: Date())
        let timeText = { (d: Date?) -> String in
            guard let d else { return "—" }
            let f = DateFormatter()
        f.locale = AppLanguage.saved.locale
            f.locale = AppLanguage.saved.locale
            f.timeStyle = .short
            f.dateStyle = .none
            return f.string(from: d)
        }
        var daylight = ""
        if let rise = times.rise, let set = times.set {
            let minutes = Int(set.timeIntervalSince(rise) / 60)
            daylight = " · " + L10n.tr("%lld h %lld min of daylight", minutes / 60, minutes % 60)
        }
        return Card {
            HStack(spacing: 14) {
                Image(systemName: "sunrise.fill")
                    .font(.title2)
                    .symbolRenderingMode(.multicolor)
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.tr("Sunrise %@  ·  Sunset %@", timeText(times.rise), timeText(times.set)))
                        .font(.subheadline.weight(.semibold))
                    Text(L10n.tr("Today") + daylight)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
        }
    }

    private func sectionLabel(_ text: String, icon: String) -> some View {
        Label(L10n.tr(text), systemImage: icon)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.white.opacity(0.7))
            .textCase(.uppercase)
    }

    private func tiles(_ c: Current) -> some View {
        let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
        return LazyVGrid(columns: columns, spacing: 12) {
            tile(.wind, L10n.tr("Wind"), units.windMph(c.wind_mph, digits: 1),
                 c.wind_dir.map { L10n.tr("From the %@ · Gusts %@", Compass.label($0, words: windDirection == "words"), units.windMph(c.gust_mph, digits: 0)) } ?? L10n.tr("Gusts %@", units.windMph(c.gust_mph, digits: 0)),
                 "wind", arrow: c.wind_dir)
            tile(.pressure, L10n.tr("Pressure"), units.pressureInHg(c.pressure_inhg),
                 L10n.tr(units.pressureReference == .station ? "At station" : "Sea level"), "gauge.medium")
            tile(.humidity, L10n.tr("Humidity"), c.hum_out.map { String(format: "%.0f%%", $0) } ?? "—", L10n.tr("Dew point %@", units.tempF(c.dew_f)), "humidity.fill")
            tile(.rain, L10n.tr("Rain today"), units.rainInches(c.rain_daily), L10n.tr("Rate %@", units.rainInches(c.rain_rate, perHour: true)), "cloud.rain.fill")
            tile(.uv, L10n.tr("UV index"), c.uvi.map { String(format: "%.0f", $0) } ?? "—", L10n.tr("Solar %@", c.solar_wm2.map { String(format: "%.0f W/m²", $0) } ?? "—"), "sun.max.fill")
            tile(.indoor, L10n.tr("Indoor"), units.tempF(c.temp_in_f), L10n.tr("Humidity %@", c.hum_in.map { String(format: "%.0f%%", $0) } ?? "—"), "house.fill")
        }
    }

    private func tile(_ kind: DetailKind, _ title: String, _ value: String, _ sub: String, _ icon: String, arrow: Double? = nil) -> some View {
        NavigationLink(destination: MetricDetailView(kind: kind, store: store)) {
            Card {
                // Every tile has the same fixed rows, so all six bubbles are exactly the same
                // size whatever their icon or how many lines the small print takes.
                VStack(alignment: .leading, spacing: 6) {
                    Label {
                        Text(title)
                    } icon: {
                        Image(systemName: icon)
                            .frame(width: 18, height: 18)
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(height: 18, alignment: .leading)
                    HStack(spacing: 8) {
                        Text(value)
                            .font(.title.weight(.medium))
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                        if let arrow {
                            Image(systemName: "location.north.fill")
                                .font(.body)
                                .rotationEffect(.degrees(arrow + 180))
                        }
                    }
                    .frame(height: 34, alignment: .leading)
                    .foregroundStyle(.white)
                    Text(sub)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(height: 32, alignment: .topLeading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 96, alignment: .topLeading)
            }
        }
        .buttonStyle(.plain)
    }

    private func statusLine(_ c: Current) -> some View {
        let age = Int(Date().timeIntervalSince1970) - c.ts
        let text = age < 120 ? L10n.tr("Live · updated just now") : L10n.tr("Last reading %lld min ago", age / 60)
        return Text(text)
            .font(.caption)
            .foregroundStyle(.white.opacity(0.7))
            .frame(maxWidth: .infinity)
    }

    private func updateBanner(_ m: AppManifest) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.down.circle.fill").font(.title2).foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.tr("Update available")).font(.subheadline.weight(.semibold))
                Text(L10n.tr("Version %@", m.version) + (m.notes.map { " · \($0)" } ?? "")).font(.caption).opacity(0.8)
            }
            Spacer()
            Button(L10n.tr("Install")) { Updater.install(m) }
                .buttonStyle(.borderedProminent)
        }
        .foregroundStyle(.white)
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func clock(_ ts: Int) -> String {
        let f = DateFormatter()
        f.locale = AppLanguage.saved.locale
        f.timeStyle = .short
        f.dateStyle = .none
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }
}
