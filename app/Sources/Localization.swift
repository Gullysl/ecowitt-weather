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
        let format = bundle.localizedString(forKey: key, value: key, table: nil)
        return args.isEmpty ? format : String(format: format, arguments: args)
    }

    private static var bundle: Bundle {
        let language = AppLanguage.saved
        guard language != .system,
              let path = Bundle.main.path(forResource: language.rawValue, ofType: "lproj"),
              let bundle = Bundle(path: path) else { return Bundle.main }
        return bundle
    }
}
