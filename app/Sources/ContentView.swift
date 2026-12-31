import SwiftUI

struct ContentView: View {
    @StateObject private var store = WeatherStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            NowView(store: store)
                .tabItem { Label(L10n.tr("Now"), systemImage: "thermometer.medium") }
            ForecastView(store: store)
                .tabItem { Label(L10n.tr("Forecast"), systemImage: "cloud.sun.fill") }
            HistoryView(store: store)
                .tabItem { Label(L10n.tr("History"), systemImage: "chart.xyaxis.line") }
            AlertsView()
                .tabItem { Label(L10n.tr("Alerts"), systemImage: "bell.badge.fill") }
            SettingsView(store: store)
                .tabItem { Label(L10n.tr("Settings"), systemImage: "gearshape.fill") }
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
            // Poll the live reading every 15 seconds; refresh the heavier forecast, charts,
            // stats and accuracy data every two minutes.
            for _ in 0..<8 {
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                if Task.isCancelled { return }
                await store.refresh(light: true)
            }
        }
    }
}
