import Foundation
import SwiftUI

/// Languages the app can show. `system` follows the iPhone's own language.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, en, fr

    static let storageKey = "appLanguage"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return L10n.tr("Phone language")
        case .en: return "English"
        case .fr: return "Français"
        }
    }

    static var saved: AppLanguage {
        AppLanguage(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .system
    }

    var locale: Locale {
        self == .system ? .autoupdatingCurrent : Locale(identifier: rawValue)
    }
}

/// Looks up text in the language chosen in Settings, for strings that are not SwiftUI literals.
enum L10n {
    static func tr(_ key: String, _ args: CVarArg...) -> String {
        let format = localized(key)
        return args.isEmpty ? format : String(format: format, arguments: args)
    }

    /// Explicitly resolve the chosen app language instead of relying on the phone's language.
    /// English is the development language and its strings are the catalog keys themselves,
    /// so no en.lproj exists in the built app — without this branch a French phone would keep
    /// showing French even when Settings is set to English.
    private static func localized(_ key: String) -> String {
        let language = AppLanguage.saved
        if language == .en { return key }
        if language == .fr,
           let path = Bundle.main.path(forResource: "fr", ofType: "lproj"),
           let bundle = Bundle(path: path) {
            return bundle.localizedString(forKey: key, value: key, table: nil)
        }
        return Bundle.main.localizedString(forKey: key, value: key, table: nil)
    }
}
