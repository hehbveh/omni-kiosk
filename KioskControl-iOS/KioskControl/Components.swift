import SwiftUI

struct StatusDot: View {
    let online: Bool
    var body: some View {
        Circle()
            .fill(online ? Theme.ok : Theme.bad)
            .frame(width: 9, height: 9)
            .overlay(Circle().stroke((online ? Theme.ok : Theme.bad).opacity(0.35), lineWidth: 4))
    }
}

struct BatteryRing: View {
    let level: Int?
    let plugged: Bool
    var size: CGFloat = 54

    var color: Color {
        guard let level else { return .secondary }
        if plugged { return Theme.ok }
        if level <= 15 { return Theme.bad }
        if level <= 30 { return Theme.warn }
        return Theme.ok
    }

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: size * 0.1)
            Circle()
                .trim(from: 0, to: CGFloat(level ?? 0) / 100)
                .stroke(color, style: StrokeStyle(lineWidth: size * 0.1, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                if plugged {
                    Image(systemName: "bolt.fill").font(.system(size: size * 0.18)).foregroundStyle(color)
                }
                Text(level.map { "\($0)" } ?? "?")
                    .font(.system(size: size * 0.28, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
        }
        .frame(width: size, height: size)
        .animation(.easeOut, value: level)
    }
}

struct StatTile: View {
    let icon: String
    let title: String
    let value: String
    var detail: String? = nil
    var tint: Color = Theme.accent

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.medium))
                .foregroundStyle(tint)
            Text(value)
                .font(.title3.weight(.semibold))
                .lineLimit(1).minimumScaleFactor(0.7)
            if let detail {
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct ActionButton: View {
    let title: String
    let icon: String
    var tint: Color = Theme.accent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.title2)
                Text(title).font(.caption.weight(.medium)).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 78)
            .foregroundStyle(tint)
            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

extension DeviceStatus {
    var signalText: String {
        guard let r = wifiRssi else { return online == true ? "Online" : "Offline" }
        switch r {
        case (-55)...: return "Excellent"
        case (-67)...: return "Good"
        case (-75)...: return "Fair"
        default: return "Weak"
        }
    }

    var signalIcon: String {
        guard online == true else { return "wifi.slash" }
        guard let r = wifiRssi else { return "wifi" }
        return r >= -67 ? "wifi" : "wifi.exclamationmark"
    }
}
