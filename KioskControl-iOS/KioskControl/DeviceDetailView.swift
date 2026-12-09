import SwiftUI

struct DeviceDetailView: View {
    @Environment(AppModel.self) private var model
    let deviceID: String

    @State private var screenshot: UIImage?
    @State private var waitingForShot: Int64?
    @State private var showFullShot = false
    @State private var confirmReboot = false
    @State private var showURLSheet = false
    @State private var showWifiSheet = false
    @State private var brightness: Double = 180
    @State private var editingBrightness = false

    var body: some View {
        if let device = model.device(id: deviceID) {
            content(device)
        } else {
            ContentUnavailableView("Tablet not found", systemImage: "questionmark.app")
        }
    }

    private func content(_ device: Device) -> some View {
        let s = device.status
        let online = device.isOnline(now: model.serverNow)
        return ScrollView {
            VStack(spacing: 20) {
                header(device, online: online)
                screenshotCard(device)
                statsGrid(s)
                actions(device)
                brightnessCard(device)
                settingsCard(device)
                updateCard(device)
                history(device)
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(device.name)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.refresh() }
        .task(id: device.screenshotAt) {
            if let img = await model.screenshot(for: device) {
                withAnimation { screenshot = img }
            }
            if let w = waitingForShot, (device.screenshotAt ?? 0) > w { waitingForShot = nil }
        }
        .onAppear { brightness = Double(s.brightness ?? 180) }
        .onChange(of: s.brightness) { _, new in
            if !editingBrightness, let new { brightness = Double(new) }
        }
        .confirmationDialog("Reboot \(device.name)?", isPresented: $confirmReboot, titleVisibility: .visible) {
            Button("Reboot", role: .destructive) { Task { await model.send(.reboot, to: device) } }
        } message: {
            Text("The kiosk is back in about a minute.")
        }
        .sheet(isPresented: $showURLSheet) { URLSheet(device: device) }
        .sheet(isPresented: $showWifiSheet) { WifiSheet(device: device) }
        .fullScreenCover(isPresented: $showFullShot) {
            ScreenshotViewer(image: screenshot)
        }
    }

    // MARK: sections

    private func header(_ device: Device, online: Bool) -> some View {
        HStack(spacing: 10) {
            StatusDot(online: online)
            Text(online ? "Online" : "Offline")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(online ? Theme.ok : Theme.bad)
            Text("· seen \(Format.ago(model.serverNow - device.lastSeen))")
                .font(.subheadline).foregroundStyle(.secondary)
            Spacer()
            if device.status.locked == true {
                Label("Kiosk locked", systemImage: "lock.fill")
                    .font(.caption.weight(.medium)).foregroundStyle(.secondary)
            } else {
                Label("Not locked", systemImage: "lock.open.fill")
                    .font(.caption.weight(.medium)).foregroundStyle(Theme.warn)
            }
        }
    }

    private func screenshotCard(_ device: Device) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Theme.navy)
                if let screenshot {
                    Image(uiImage: screenshot)
                        .resizable().scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .padding(8)
                        .onTapGesture { showFullShot = true }
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "photo.on.rectangle").font(.largeTitle)
                        Text("No screenshot yet").font(.subheadline)
                    }
                    .foregroundStyle(.white.opacity(0.5))
                }
                if waitingForShot != nil {
                    ProgressView().tint(.white).padding(14)
                        .background(.ultraThinMaterial, in: Circle())
                }
            }
            .aspectRatio(16 / 10, contentMode: .fit)

            HStack {
                if let at = device.screenshotAt {
                    Text("Captured \(Format.ago(model.serverNow - at))").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    waitingForShot = device.screenshotAt ?? 0
                    Task {
                        if await !model.send(.screenshot, to: device) { waitingForShot = nil }
                    }
                } label: {
                    Label("Take screenshot", systemImage: "camera.viewfinder")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .disabled(waitingForShot != nil)
            }
            if let url = device.status.url {
                Label(url, systemImage: "globe")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
        }
    }

    private func statsGrid(_ s: DeviceStatus) -> some View {
        let cols = [GridItem(.adaptive(minimum: 150), spacing: 12)]
        let batteryTint: Color = {
            guard let b = s.battery else { return .secondary }
            if s.plugged == true { return Theme.ok }
            return b <= 15 ? Theme.bad : b <= 30 ? Theme.warn : Theme.ok
        }()
        return LazyVGrid(columns: cols, spacing: 12) {
            StatTile(icon: s.plugged == true ? "battery.100.bolt" : "battery.75", title: "Battery",
                     value: s.battery.map { "\($0)%" } ?? "?",
                     detail: [s.plugged == true ? "Charging" : "On battery",
                              s.tempC.map { String(format: "%.0f°C", $0) }].compactMap { $0 }.joined(separator: " · "),
                     tint: batteryTint)
            StatTile(icon: s.signalIcon, title: "Network",
                     value: s.online == true ? s.signalText : "No internet",
                     detail: [s.wifiRssi.map { "\($0) dBm" }, s.ip].compactMap { $0 }.joined(separator: " · "),
                     tint: s.online == true ? Theme.accent : Theme.bad)
            StatTile(icon: "memorychip", title: "Memory",
                     value: s.memFreeMb.map { "\($0) MB free" } ?? "?",
                     detail: s.memTotalMb.map { "of \($0) MB" })
            StatTile(icon: "clock.arrow.circlepath", title: "Uptime",
                     value: s.uptimeMs.map(Format.duration) ?? "?",
                     detail: s.screenOn == false ? "Screen off" : "Screen on")
            StatTile(icon: "app.badge", title: "Kiosk app",
                     value: s.appVersion.map { "v\($0)" } ?? "?",
                     detail: "Android \(s.android ?? "?")")
            StatTile(icon: "ipad.landscape", title: "Device",
                     value: s.model ?? "?",
                     detail: nil)
        }
    }

    private func actions(_ device: Device) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Actions")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                ActionButton(title: "Reload", icon: "arrow.clockwise") {
                    Task { await model.send(.reload, to: device) }
                }
                ActionButton(title: "Clear cache", icon: "trash.circle") {
                    Task { await model.send(.clearCache, to: device) }
                }
                ActionButton(title: "Ping", icon: "dot.radiowaves.left.and.right") {
                    Task { await model.send(.ping, to: device) }
                }
                ActionButton(title: "Reboot", icon: "power", tint: Theme.bad) {
                    confirmReboot = true
                }
            }
        }
    }

    private func brightnessCard(_ device: Device) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Screen brightness")
            HStack(spacing: 12) {
                Image(systemName: "sun.min").foregroundStyle(.secondary)
                Slider(value: $brightness, in: 1...255) { editing in
                    editingBrightness = editing
                    if !editing {
                        Task { await model.send(.brightness, to: device, payload: ["level": Int(brightness)]) }
                    }
                }
                Image(systemName: "sun.max.fill").foregroundStyle(Theme.gold)
                Text("\(Int(brightness * 100 / 255))%")
                    .font(.subheadline.monospacedDigit()).frame(width: 44, alignment: .trailing)
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private func settingsCard(_ device: Device) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Configuration")
            VStack(spacing: 0) {
                row(icon: "globe", title: "Kiosk URL",
                    value: device.status.startUrl?.replacingOccurrences(of: "https://", with: "") ?? "?") {
                    showURLSheet = true
                }
                Divider().padding(.leading, 48)
                row(icon: "wifi", title: "Wi-Fi network", value: "Add or change") {
                    showWifiSheet = true
                }
            }
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private func updateCard(_ device: Device) -> some View {
        let installed = device.status.appVersionCode ?? 0
        let latest = model.latestApk
        let newer = (latest?.versionCode ?? 0) > installed
        return VStack(alignment: .leading, spacing: 10) {
            sectionTitle("App update")
            HStack(spacing: 14) {
                Image(systemName: newer ? "arrow.down.app.fill" : "checkmark.seal.fill")
                    .font(.title).foregroundStyle(newer ? Theme.accent : Theme.ok)
                VStack(alignment: .leading, spacing: 3) {
                    Text(newer ? "Update available" : "Up to date").font(.headline)
                    Text("Installed v\(device.status.appVersion ?? "?") · Server v\(latest?.versionName ?? "–")")
                        .font(.caption).foregroundStyle(.secondary)
                    if let err = device.status.updateError {
                        Text(err).font(.caption).foregroundStyle(Theme.bad)
                    }
                }
                Spacer()
                Button(newer ? "Install" : "Reinstall") {
                    guard let latest else { return }
                    let url = latest.url ?? (model.server + "/apk/" + latest.file)
                    Task { await model.send(.update, to: device, payload: ["url": url]) }
                }
                .buttonStyle(.borderedProminent)
                .disabled(latest == nil)
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .task { await model.refreshLatestApk() }
    }

    private func history(_ device: Device) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("Recent commands")
            if device.commands.isEmpty {
                Text("Nothing sent yet.").font(.subheadline).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(14)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(device.commands.enumerated()), id: \.element.id) { i, c in
                        if i > 0 { Divider().padding(.leading, 44) }
                        CommandRow(command: c, now: model.serverNow)
                    }
                }
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }

    // MARK: helpers

    private func sectionTitle(_ t: String) -> some View {
        Text(t).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 4)
    }

    private func row(icon: String, title: String, value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).foregroundStyle(Theme.accent).frame(width: 22)
                Text(title)
                Spacer()
                Text(value).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct CommandRow: View {
    let command: KioskCommand
    let now: Int64

    private var stateIcon: (String, Color) {
        switch command.state {
        case "done": ("checkmark.circle.fill", Theme.ok)
        case "failed": ("xmark.circle.fill", Theme.bad)
        case "sent": ("arrow.up.circle.fill", Theme.warn)
        default: ("clock.fill", Theme.warn)
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: stateIcon.0).foregroundStyle(stateIcon.1).font(.title3)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(CommandType(rawValue: command.type)?.title ?? command.type).font(.subheadline.weight(.medium))
                    Spacer()
                    Text(Format.ago(now - command.createdAt)).font(.caption).foregroundStyle(.secondary)
                }
                if let p = command.payloadSummary {
                    Text(p).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                if let r = command.result, !r.isEmpty {
                    Text(r).font(.caption).foregroundStyle(command.state == "failed" ? Theme.bad : .secondary)
                } else if command.state != "done" && command.state != "failed" {
                    Text(command.state == "sent" ? "Delivered, running…" : "Waiting for the tablet…")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(14)
    }
}

struct ScreenshotViewer: View {
    let image: UIImage?
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
                    .scaleEffect(scale)
                    .gesture(MagnifyGesture().onChanged { scale = max(1, $0.magnification) }
                        .onEnded { _ in withAnimation { scale = 1 } })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill").font(.largeTitle)
                    .symbolRenderingMode(.palette).foregroundStyle(.white, .white.opacity(0.25))
            }
            .padding()
        }
    }
}

struct URLSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let device: Device
    @State private var url = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("https://", text: $url)
                        .keyboardType(.URL).textContentType(.URL)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                } footer: {
                    Text("The kiosk opens this page and returns to it after 3 minutes of no touches. Must start with https://.")
                }
            }
            .navigationTitle("Kiosk URL")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            if await model.send(.setURL, to: device, payload: ["url": url.trimmingCharacters(in: .whitespaces)]) {
                                dismiss()
                            }
                        }
                    }
                    .disabled(!url.hasPrefix("https://"))
                }
            }
            .onAppear { url = device.status.startUrl ?? "https://" }
        }
        .presentationDetents([.medium])
    }
}

struct WifiSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let device: Device
    @State private var ssid = ""
    @State private var password = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Network name", text: $ssid)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("Password", text: $password)
                        .textContentType(.password)
                } footer: {
                    Text("WPA2/WPA3 networks. Leave the password empty for an open network. The password is deleted from the server once the tablet has it. If the details are wrong the tablet may go offline until someone fixes it over USB.")
                }
            }
            .navigationTitle("Wi-Fi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Connect") {
                        Task {
                            if await model.send(.wifi, to: device, payload: ["ssid": ssid, "password": password]) {
                                dismiss()
                            }
                        }
                    }
                    .disabled(ssid.isEmpty || (!password.isEmpty && password.count < 8))
                }
            }
        }
        .presentationDetents([.medium])
    }
}
