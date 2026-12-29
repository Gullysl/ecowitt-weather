import SwiftUI

struct ContentView: View {
    @StateObject private var store = WeatherStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            NowView(store: store)
                .tabItem { Label("Now", systemImage: "thermometer.medium") }
            ForecastView(store: store)
                .tabItem { Label("Forecast", systemImage: "cloud.sun.fill") }
            HistoryView(store: store)
                .tabItem { Label("History", systemImage: "chart.xyaxis.line") }
            AlertsView()
                .tabItem { Label("Alerts", systemImage: "bell.badge.fill") }
            SettingsView(store: store)
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
        }
        .preferredColorScheme(.dark)
        .task { await loop() }
        .onChange(of: scenePhase) { phase in
            if phase == .active { Task { await store.refresh() } }
        }
    }

    private func loop() async {
        // Check for an app update in the background so it never delays the first reading.
        Task { await store.checkUpdate() }
        while !Task.isCancelled {
            await store.refresh()
            // The station logs a reading every minute; polling twice a minute keeps the
            // screen within about half a minute of the latest reading.
            try? await Task.sleep(nanoseconds: 30_000_000_000)
        }
    }
}
