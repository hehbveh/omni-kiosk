import Foundation

/// Any JSON value, used for command payloads whose shape depends on the command type.
enum JSONValue: Codable, Hashable {
    case string(String), number(Double), bool(Bool), null
    case array([JSONValue]), object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .bool(let v): try c.encode(v)
        case .null: try c.encodeNil()
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        }
    }

    var display: String {
        switch self {
        case .string(let v): return v
        case .number(let v): return v.rounded() == v ? String(Int(v)) : String(v)
        case .bool(let v): return v ? "yes" : "no"
        case .null: return "–"
        case .array(let v): return v.map(\.display).joined(separator: ", ")
        case .object(let v): return v.map { "\($0.key): \($0.value.display)" }.joined(separator: ", ")
        }
    }
}

struct DeviceStatus: Codable, Hashable {
    var battery: Int?
    var plugged: Bool?
    var tempC: Double?
    var online: Bool?
    var ip: String?
    var wifiRssi: Int?
    var memFreeMb: Int?
    var memTotalMb: Int?
    var locked: Bool?
    var uptimeMs: Int64?
    var screenOn: Bool?
    var brightness: Int?
    var appVersion: String?
    var appVersionCode: Int?
    var android: String?
    var model: String?
    var startUrl: String?
    var url: String?
    var updateError: String?
}

struct KioskCommand: Codable, Hashable, Identifiable {
    var id: Int
    var type: String
    var payload: [String: JSONValue]?
    var state: String
    var result: String?
    var createdAt: Int64
    var doneAt: Int64?

    var payloadSummary: String? {
        guard let p = payload, !p.isEmpty, p["scrubbed"] == nil else { return nil }
        return p.sorted { $0.key < $1.key }.map { $0.value.display }.joined(separator: " · ")
    }
}

struct Device: Codable, Hashable, Identifiable {
    var id: String
    var name: String
    var status: DeviceStatus
    var lastSeen: Int64
    var screenshotAt: Int64?
    var commands: [KioskCommand]

    func isOnline(now: Int64) -> Bool { now - lastSeen < 45_000 }
}

struct DevicesResponse: Codable {
    var now: Int64
    var devices: [Device]
}

struct LatestApk: Codable, Hashable {
    var versionCode: Int
    var versionName: String
    var file: String
    /// GitHub Release download URL (newer servers). Falls back to /apk/<file> on the server.
    var url: String?
    var release: String?
}

/// Commands the server accepts. Keep in sync with kiosk-cloud/lib/util.js.
enum CommandType: String {
    case ping, reload, clearCache = "clear_cache", screenshot, reboot
    case setURL = "set_url", brightness, wifi, update

    var title: String {
        switch self {
        case .ping: "Ping"
        case .reload: "Reload page"
        case .clearCache: "Clear cache"
        case .screenshot: "Screenshot"
        case .reboot: "Reboot"
        case .setURL: "Change URL"
        case .brightness: "Brightness"
        case .wifi: "Wi-Fi"
        case .update: "App update"
        }
    }
}

enum Format {
    static func ago(_ ms: Int64) -> String {
        let s = max(0, ms / 1000)
        if s < 60 { return "\(s)s ago" }
        if s < 3600 { return "\(s / 60)m ago" }
        if s < 86_400 { return "\(s / 3600)h ago" }
        return "\(s / 86_400)d ago"
    }

    static func duration(_ ms: Int64) -> String {
        let m = ms / 60_000, d = m / 1440, h = (m % 1440) / 60
        if d > 0 { return "\(d)d \(h)h" }
        if h > 0 { return "\(h)h \(m % 60)m" }
        return "\(m)m"
    }
}
