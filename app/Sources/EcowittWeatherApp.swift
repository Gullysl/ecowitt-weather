import UIKit
import SwiftUI
import UserNotifications

@main
struct EcowittWeatherApp: App {
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let tabBar = UITabBarAppearance()
        tabBar.configureWithOpaqueBackground()
        tabBar.backgroundColor = UIColor(white: 0.16, alpha: 1)
        tabBar.shadowColor = .clear
        tabBar.stackedLayoutAppearance.selected.iconColor = .white
        tabBar.stackedLayoutAppearance.selected.titleTextAttributes = [.foregroundColor: UIColor.white]
        tabBar.stackedLayoutAppearance.normal.iconColor = UIColor(white: 0.62, alpha: 1)
        tabBar.stackedLayoutAppearance.normal.titleTextAttributes = [.foregroundColor: UIColor(white: 0.62, alpha: 1)]
        UITabBar.appearance().standardAppearance = tabBar
        UITabBar.appearance().scrollEdgeAppearance = tabBar
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
        Notifier.registerBackgroundTask()
    }

    @AppStorage(AppLanguage.storageKey) private var language = AppLanguage.system.rawValue

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.locale, (AppLanguage(rawValue: language) ?? .system).locale)
                .id(language)
        }
        .onChange(of: scenePhase) { phase in
            if phase == .background {
                Notifier.scheduleBackgroundCheck()
            }
        }
    }
}
