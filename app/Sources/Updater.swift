import Foundation
import UIKit

enum Updater {
    static var installedVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    static var installedBuild: Int {
        Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0") ?? 0
    }

    static func fetchManifest(_ client: APIClient) async throws -> AppManifest {
        try await client.manifest()
    }

    static func isNewer(_ m: AppManifest) -> Bool {
        m.build > installedBuild
    }

    static func install(_ m: AppManifest) {
        guard let encoded = m.ipa_url.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "apple-magnifier://install?url=\(encoded)") else { return }
        UIApplication.shared.open(url)
    }
}
