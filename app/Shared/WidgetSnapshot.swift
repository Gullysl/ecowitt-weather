import Foundation

enum AppGroup {
    static let id = "group.com.gullysl.ecowittweather"
    static let snapshotKey = "widget.snapshot"
}

/// What the widgets show. The app writes it after each refresh; the widgets only read it.
/// Newer fields are optional so a snapshot written by an older build still decodes.
struct WidgetSnapshot: Codable {
    var updated: Double
    var temperature: String
    var temperatureC: Double?
    var feelsLike: String
    var condition: String
    var conditionKey: String?
    var symbol: String
    var highLow: String
    var rain: String
    var station: String
    var stationLevel: String?
    var trend: [Double]?
    var latitude: Double?
    var longitude: Double?

    static func load() -> WidgetSnapshot? {
        guard let data = UserDefaults(suiteName: AppGroup.id)?.data(forKey: AppGroup.snapshotKey) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults(suiteName: AppGroup.id)?.set(data, forKey: AppGroup.snapshotKey)
    }
}
