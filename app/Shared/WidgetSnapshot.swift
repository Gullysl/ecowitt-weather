import Foundation

enum AppGroup {
    static let id = "group.com.gullysl.ecowittweather"
    static let snapshotKey = "widget.snapshot"
}

/// What the home screen widget shows. The app writes it after each refresh; the widget only reads it.
struct WidgetSnapshot: Codable {
    var updated: Double
    var temperature: String
    var feelsLike: String
    var condition: String
    var symbol: String
    var highLow: String
    var rain: String
    var station: String

    static func load() -> WidgetSnapshot? {
        guard let data = UserDefaults(suiteName: AppGroup.id)?.data(forKey: AppGroup.snapshotKey) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults(suiteName: AppGroup.id)?.set(data, forKey: AppGroup.snapshotKey)
    }
}
