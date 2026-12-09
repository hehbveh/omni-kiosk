import SwiftUI
import Observation

@MainActor
@Observable
final class AppModel {
    static let defaultServer = "https://omni-kiosk-control.pages.dev"

    var server: String = UserDefaults.standard.string(forKey: "server") ?? AppModel.defaultServer
    private(set) var isSignedIn = false
    private(set) var devices: [Device] = []
    private(set) var serverNow: Int64 = 0
    private(set) var lastUpdated: Date?
    private(set) var latestApk: LatestApk?
    private(set) var loadError: String?
    var toast: Toast?

    private var client: APIClient?
    private var pollTask: Task<Void, Never>?
    private var screenshots: [String: (stamp: Int64, image: UIImage)] = [:]

    struct Toast: Identifiable, Equatable {
        let id = UUID()
        let text: String
        let isError: Bool
    }

    init() {
        if let pw = Keychain.load(account: "admin"), let url = URL(string: server) {
            client = APIClient(baseURL: url, password: pw)
            isSignedIn = true
        }
    }

    // MARK: sign in / out

    func signIn(server: String, password: String) async throws {
        let trimmed = server.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: trimmed), url.scheme == "https" else { throw APIError.badURL }
        let c = APIClient(baseURL: url, password: password)
        let resp = try await c.devices()
        self.server = trimmed
        UserDefaults.standard.set(trimmed, forKey: "server")
        Keychain.save(password, account: "admin")
        client = c
        apply(resp)
        isSignedIn = true
        startPolling()
    }

    func signOut() {
        stopPolling()
        Keychain.delete(account: "admin")
        client = nil
        devices = []
        screenshots = [:]
        isSignedIn = false
    }

    // MARK: polling

    func startPolling() {
        guard isSignedIn, pollTask == nil else { return }
        pollTask = Task { [weak self] in
            if let c = self?.client { self?.latestApk = await c.latestApk() }
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    func refresh() async {
        guard let client else { return }
        do {
            apply(try await client.devices())
            loadError = nil
        } catch APIError.unauthorized {
            signOut()
            toast = Toast(text: "Password changed or wrong. Sign in again.", isError: true)
        } catch {
            loadError = (error as? LocalizedError)?.errorDescription ?? "Can't reach the server."
        }
    }

    func refreshLatestApk() async {
        if let client { latestApk = await client.latestApk() }
    }

    private func apply(_ resp: DevicesResponse) {
        devices = resp.devices
        serverNow = resp.now
        lastUpdated = .now
    }

    func device(id: String) -> Device? { devices.first { $0.id == id } }

    // MARK: commands

    @discardableResult
    func send(_ type: CommandType, to device: Device, payload: [String: Any] = [:]) async -> Bool {
        guard let client else { return false }
        do {
            try await client.send(deviceID: device.id, type: type, payload: payload)
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            toast = Toast(text: "\(type.title) sent. The tablet picks it up within ~15s.", isError: false)
            await refresh()
            return true
        } catch {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            toast = Toast(text: (error as? LocalizedError)?.errorDescription ?? "Couldn't send.", isError: true)
            return false
        }
    }

    /// Latest screenshot for a device, downloaded once per new capture.
    func screenshot(for device: Device) async -> UIImage? {
        guard let stamp = device.screenshotAt, let client else { return nil }
        if let cached = screenshots[device.id], cached.stamp == stamp { return cached.image }
        guard let data = try? await client.screenshot(deviceID: device.id), let img = UIImage(data: data) else {
            return screenshots[device.id]?.image
        }
        screenshots[device.id] = (stamp, img)
        return img
    }
}
