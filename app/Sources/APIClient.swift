import Foundation

enum APIError: LocalizedError {
    case notConfigured
    case badStatus(Int)
    case cancelled
    case unreachable

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "Set your server address and token in Settings."
        case .badStatus(let code): return "Server returned \(code)."
        case .cancelled: return "Request cancelled."
        case .unreachable: return "Can't reach the server."
        }
    }
}

struct APIClient {
    let baseURL: String
    let token: String

    func request(_ path: String) async throws -> Data {
        guard !baseURL.isEmpty, !token.isEmpty, let url = URL(string: baseURL + path) else {
            throw APIError.notConfigured
        }
        var req = URLRequest(url: url)
        req.setValue(token, forHTTPHeaderField: "X-Token")
        req.timeoutInterval = 12
        req.cachePolicy = .reloadIgnoringLocalCacheData
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                throw APIError.badStatus(http.statusCode)
            }
            return data
        } catch let error as APIError {
            throw error
        } catch is CancellationError {
            throw APIError.cancelled
        } catch let error as URLError where error.code == .cancelled {
            throw APIError.cancelled
        } catch {
            if Task.isCancelled { throw APIError.cancelled }
            throw APIError.unreachable
        }
    }

    func current() async throws -> Current {
        try JSONDecoder().decode(Current.self, from: try await request("/api/current"))
    }

    func history(_ range: HistoryRange) async throws -> History {
        try JSONDecoder().decode(History.self, from: try await request("/api/history?range=\(range.rawValue)"))
    }

    func forecast() async throws -> Forecast {
        try JSONDecoder().decode(Forecast.self, from: try await request("/api/forecast"))
    }

    func explain() async throws -> Explain {
        try JSONDecoder().decode(Explain.self, from: try await request("/api/forecast/explain"))
    }

    func accuracy() async throws -> Accuracy {
        try JSONDecoder().decode(Accuracy.self, from: try await request("/api/forecast/accuracy"))
    }

    func stationStats() async throws -> StationStats {
        try JSONDecoder().decode(StationStats.self, from: try await request("/api/stats"))
    }

    func verify(hours: Int = 24) async throws -> Verify {
        try JSONDecoder().decode(Verify.self, from: try await request("/api/verify?hours=\(hours)"))
    }

    func daily(days: Int = 30) async throws -> DailyList {
        try JSONDecoder().decode(DailyList.self, from: try await request("/api/daily?days=\(days)"))
    }

    func records(_ range: HistoryRange = .all) async throws -> StationRecords {
        try JSONDecoder().decode(StationRecords.self, from: try await request("/api/records?range=\(range.rawValue)"))
    }

    func status() async throws -> ServerStatus {
        try JSONDecoder().decode(ServerStatus.self, from: try await request("/api/status"))
    }

    func manifest() async throws -> AppManifest {
        try JSONDecoder().decode(AppManifest.self, from: try await request("/api/app/manifest"))
    }
}
