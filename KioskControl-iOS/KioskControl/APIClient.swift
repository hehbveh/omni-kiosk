import Foundation

enum APIError: LocalizedError {
    case unauthorized
    case lockedOut(String)
    case server(String)
    case badURL

    var errorDescription: String? {
        switch self {
        case .unauthorized: "Wrong password."
        case .lockedOut(let m): m.prefix(1).uppercased() + m.dropFirst() + "."
        case .server(let m): m
        case .badURL: "That server address isn't valid."
        }
    }
}

/// Talks to the kiosk control server (kiosk-cloud) with the admin password.
struct APIClient {
    let baseURL: URL
    let password: String

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    private func request(_ path: String, method: String = "GET", body: [String: Any]? = nil) async throws -> Data {
        var req = URLRequest(url: baseURL.appending(path: path))
        req.httpMethod = method
        req.timeoutInterval = 15
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("Bearer \(password)", forHTTPHeaderField: "Authorization")
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let message = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
        switch code {
        case 200..<300: return data
        case 401: throw APIError.unauthorized
        case 429: throw APIError.lockedOut(message ?? "too many wrong passwords, try again later")
        default: throw APIError.server(message ?? "Server error \(code)")
        }
    }

    func devices() async throws -> DevicesResponse {
        try Self.decoder.decode(DevicesResponse.self, from: await request("api/admin/devices"))
    }

    func send(deviceID: String, type: CommandType, payload: [String: Any] = [:]) async throws {
        _ = try await request("api/admin/command", method: "POST",
                              body: ["device_id": deviceID, "type": type.rawValue, "payload": payload])
    }

    func screenshot(deviceID: String) async throws -> Data {
        var comps = URLComponents(url: baseURL.appending(path: "api/admin/screenshot"), resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "id", value: deviceID)]
        var req = URLRequest(url: comps.url!)
        req.setValue("Bearer \(password)", forHTTPHeaderField: "Authorization")
        req.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw APIError.server("No screenshot") }
        return data
    }

    func latestApk() async -> LatestApk? {
        var req = URLRequest(url: baseURL.appending(path: "apk/latest.json"))
        req.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, _) = try? await URLSession.shared.data(for: req) else { return nil }
        return try? Self.decoder.decode(LatestApk.self, from: data)
    }
}
