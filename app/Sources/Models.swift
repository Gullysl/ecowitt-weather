import Foundation

struct Current: Codable {
    let ts: Int
    let temp_out_f: Double?
    let hum_out: Double?
    let feels_f: Double?
    let dew_f: Double?
    let temp_in_f: Double?
    let hum_in: Double?
    let pressure_inhg: Double?
    let wind_mph: Double?
    let gust_mph: Double?
    let wind_dir: Double?
    let solar_wm2: Double?
    let uvi: Double?
    let rain_rate: Double?
    let rain_daily: Double?
    let battery_console: Double?
    let battery_array: Double?
    let qnh_factor: Double?
}

struct Stat: Codable {
    let avg: Double?
    let min: Double?
    let max: Double?
}

struct HistoryPoint: Decodable {
    let t: Int
    let metrics: [String: Stat]

    private struct AnyKey: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: AnyKey.self)
        let t = try container.decode(Int.self, forKey: AnyKey(stringValue: "t")!)
        var metrics: [String: Stat] = [:]
        for key in container.allKeys where key.stringValue != "t" {
            metrics[key.stringValue] = try container.decode(Stat.self, forKey: key)
        }
        self.t = t
        self.metrics = metrics
    }
}

struct History: Decodable {
    let range: String
    let bucket_seconds: Int
    let points: [HistoryPoint]
}

struct ForecastHour: Codable, Identifiable {
    let target_ts: Int
    let hours_ahead: Int
    let condition: String
    let temp: Double
    let humidity: Double?
    let pressure: Double?
    let precip_prob: Int
    let precip_amt: Double?
    let wind: Double?
    let bearing: Double?
    let raw_temp: Double?
    let correction: Double?

    var id: Int { target_ts }
}

struct ForecastDay: Codable, Identifiable {
    let date_ord: Int
    let condition: String
    let tmax: Double
    let tmin: Double
    let precip_prob: Int
    let precip_amt: Double?
    let wind: Double?

    var id: Int { date_ord }

    var date: Date {
        // Python's date.toordinal(): 2001-01-01 is ordinal 730486. Anchor in the modern
        // Gregorian era (year 1 arithmetic in Foundation is off by two days).
        let anchorOrdinal = 730486
        let cal = Calendar.current
        let base = cal.date(from: DateComponents(year: 2001, month: 1, day: 1, hour: 12)) ?? Date()
        return cal.date(byAdding: .day, value: date_ord - anchorOrdinal, to: base) ?? Date()
    }
}

struct Forecast: Codable {
    let issued: Int?
    let hours: [ForecastHour]
    let days: [ForecastDay]
}

struct AccuracyBucket: Codable {
    let hours: Int
    let mae_c: Double?
    let persistence_mae_c: Double?
    let bias_c: Double?
    let benchmark_mae_c: Double?
    let benchmark_hours: Int?
}

/// One lead bucket for a variable whose units differ from temperature:
/// wind uses mae_ms/bias_ms, humidity mae_pct/bias_pct, pressure mae_hpa/bias_hpa.
struct VariableBucket: Codable {
    let hours: Int
    let mae_ms: Double?
    let bias_ms: Double?
    let benchmark_mae_ms: Double?
    let mae_pct: Double?
    let bias_pct: Double?
    let benchmark_mae_pct: Double?
    let mae_hpa: Double?
    let bias_hpa: Double?
    let benchmark_mae_hpa: Double?
}

struct RainAmountAccuracy: Codable {
    let hours: Int
    let mae_mm: Double?
    let forecast_mm: Double?
    let measured_mm: Double?
    let benchmark_mae_mm: Double?
    let benchmark_hours: Int?
}

struct DailyAccuracy: Codable {
    let days_checked: Int
    let high_mae_c: Double?
    let low_mae_c: Double?
}

struct RainCalibration: Codable {
    let hours_checked: Int
    let hours_needed: Int
    let active: Bool
}

struct RainBucket: Codable {
    let hours: Int
    let rain_happened_pct: Int?
}

struct StationStats: Codable {
    let ts: Int?
    let battery_console: Double?
    let battery_array: Double?
    let solar_now: Double?
    let uvi_now: Double?
    let solar_peak_24h: Double?
    let solar_avg_24h: Double?
    let battery_min_24h: Double?
    let battery_avg_24h: Double?
    let battery_max_24h: Double?
    let array_low_readings_24h: Int?
    let array_samples_24h: Int?
    let readings_24h: Int?
    let readings: Int
    let first_ts: Int?
}

struct Accuracy: Codable {
    let temperature: [String: AccuracyBucket]
    let rain: [String: RainBucket]
    let wind: [String: VariableBucket]?
    let humidity: [String: VariableBucket]?
    let pressure: [String: VariableBucket]?
    let rain_amount: RainAmountAccuracy?
    let daily: DailyAccuracy?
    let rain_calibration: RainCalibration?
    let method_version: Int?
    let scored_note: String?
    let benchmark_provider: String?
    let benchmark_rows: Int?
    let benchmark_scored_hours: Int?

    /// Plain-English verdict on whether rain forecasts are separating wet hours from dry ones.
    var rainVerdict: String? {
        guard let likely = rain["likely"], let unlikely = rain["unlikely"],
              let lp = likely.rain_happened_pct, let up = unlikely.rain_happened_pct else { return nil }
        if likely.hours + unlikely.hours < 48 {
            return "Too few hours yet — treat this as provisional."
        }
        let gap = lp - up
        if gap >= 20 { return "The forecast is separating wet and dry hours well." }
        if gap >= 10 { return "It is separating wet and dry hours a little." }
        return "It is not yet separating wet and dry hours."
    }

    /// Hours-weighted mean of a variable's bucket MAE.
    func weighted(_ buckets: [String: VariableBucket]?, _ keyPath: KeyPath<VariableBucket, Double?>) -> Double? {
        var total = 0.0, hours = 0
        for bucket in (buckets ?? [:]).values {
            if let value = bucket[keyPath: keyPath], value.isFinite {
                total += value * Double(bucket.hours)
                hours += bucket.hours
            }
        }
        return hours > 0 ? total / Double(hours) : nil
    }
}

struct AppManifest: Decodable {
    let version: String
    let build: Int
    let notes: String?
    let ipa_url: String
}

enum HistoryRange: String, CaseIterable, Identifiable {
    case day = "1d"
    case week = "7d"
    case month = "30d"
    case year = "1y"
    case all = "all"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .day: return "1D"
        case .week: return "1W"
        case .month: return "1M"
        case .year: return "1Y"
        case .all: return "All"
        }
    }
}

struct VerifyPoint: Codable, Identifiable {
    let t: Int
    let lead_hours: Int
    let forecast_c: Double?
    let measured_c: Double?
    let wind_forecast_ms: Double?
    let wind_measured_ms: Double?
    let pressure_forecast_hpa: Double?
    let pressure_measured_hpa: Double?
    let humidity_forecast: Double?
    let humidity_measured: Double?

    var id: Int { t }
}

struct Verify: Codable {
    let hours: Int
    let points: [VerifyPoint]
}

struct DailyDay: Codable, Identifiable {
    let date: String
    let high_c: Double?
    let low_c: Double?
    let humidity: Double?
    let gust_mph: Double?
    let wind_mph: Double?
    let rain_in: Double?
    let peak_solar: Double?
    let readings: Int
    let complete: Bool

    var id: String { date }
}

struct DailyList: Codable {
    let days: [DailyDay]
}

struct RecordExtreme: Codable {
    let value: Double
    let ts: Int
}

struct MetricRecord: Codable {
    let high: RecordExtreme?
    let low: RecordExtreme?
}

struct StationRecords: Codable {
    let range: String
    let from: Int?
    let to: Int?
    let records: [String: MetricRecord]
}

struct ServerStatus: Codable {
    let ts: Int
    let last_reading_ts: Int?
    let reading_age_s: Int?
    let forecast_issued_ts: Int?
    let forecast_age_s: Int?
    let readings_total: Int
    let database_bytes: Int
    let disk_free_bytes: Int
    let disk_total_bytes: Int
    let load_1m: Double
    let system_uptime_s: Int?
    let latitude: Double?
    let longitude: Double?
    let qnh_factor: Double?
}

struct ExplainInputs: Codable {
    let reading_age_s: Int
    let temp_c: Double?
    let feels_c: Double?
    let dew_point_c: Double?
    let humidity: Double?
    let pressure_inhg: Double?
    let pressure_change_3h_inhg: Double?
    let wind_mph: Double?
    let gust_mph: Double?
    let solar_wm2: Double?
    let rain_rate_inhr: Double?
}

struct ExplainLearning: Codable {
    let verified_hours: Int
    let temperature_verified_hours: Int
    let rate_now: Double
    let rate_settled: Double
    let settles_after_hours: Int
    let bucket_names: [String]
    let bucket_average_c: [Double]
    let part_hours: Int
    let max_shift_c: Double
}

struct ExplainHour: Codable, Identifiable {
    let target_ts: Int
    let hours_ahead: Int
    let condition: String
    let temp: Double
    let raw_temp: Double?
    let correction: Double?
    let precip_prob: Int
    let wind: Double?

    var id: Int { target_ts }
}

struct Explain: Codable {
    let issued: Int?
    let inputs: ExplainInputs?
    let learning: ExplainLearning?
    let hours: [ExplainHour]
    let accuracy: Accuracy
    let method: [String]
}
