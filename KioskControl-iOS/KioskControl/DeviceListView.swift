import SwiftUI

struct DeviceListView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmSignOut = false

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 14) {
                    if let error = model.loadError {
                        Label(error, systemImage: "exclamationmark.icloud")
                            .font(.footnote).foregroundStyle(Theme.warn)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(Theme.warn.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    }
                    if model.devices.isEmpty && model.lastUpdated != nil {
                        ContentUnavailableView("No tablets yet", systemImage: "ipad.landscape",
                                               description: Text("Tablets appear here after their first check-in."))
                            .padding(.top, 80)
                    }
                    ForEach(model.devices) { device in
                        NavigationLink(value: device.id) {
                            DeviceCard(device: device, now: model.serverNow)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Tablets")
            .navigationDestination(for: String.self) { id in DeviceDetailView(deviceID: id) }
            .refreshable { await model.refresh() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        if let t = model.lastUpdated {
                            Text("Updated \(t.formatted(date: .omitted, time: .standard))")
                        }
                        Text(model.server.replacingOccurrences(of: "https://", with: ""))
                        Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                            confirmSignOut = true
                        }
                    } label: {
                        Image(systemName: "person.crop.circle")
                    }
                }
            }
            .confirmationDialog("Sign out of Kiosk Control?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                Button("Sign out", role: .destructive) { model.signOut() }
            }
        }
    }
}

struct DeviceCard: View {
    let device: Device
    let now: Int64

    var body: some View {
        let s = device.status
        let online = device.isOnline(now: now)
        HStack(spacing: 16) {
            BatteryRing(level: s.battery, plugged: s.plugged ?? false)
            VStack(alignment: .leading, spacing: 6) {
                Text(device.name).font(.headline)
                HStack(spacing: 6) {
                    StatusDot(online: online)
                    Text(online ? "Online" : "Offline · \(Format.ago(now - device.lastSeen))")
                        .font(.subheadline).foregroundStyle(online ? .secondary : Theme.bad)
                }
                HStack(spacing: 12) {
                    Label(s.signalText, systemImage: s.signalIcon)
                    if s.locked == true { Label("Locked", systemImage: "lock.fill") }
                    else { Label("Unlocked", systemImage: "lock.open.fill").foregroundStyle(Theme.warn) }
                }
                .font(.caption).foregroundStyle(.secondary)
                .labelStyle(.titleAndIcon)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(Rectangle())
    }
}
