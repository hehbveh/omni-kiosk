import SwiftUI

@main
struct KioskControlApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { model.startPolling() } else { model.stopPolling() }
                }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if model.isSignedIn {
                DeviceListView()
            } else {
                LoginView()
            }
        }
        .tint(Theme.accent)
        .overlay(alignment: .bottom) { ToastView() }
        .task { model.startPolling() }
    }
}

enum Theme {
    static let accent = Color(red: 0.36, green: 0.61, blue: 1.0)
    static let navy = Color(red: 0.07, green: 0.11, blue: 0.16)
    static let gold = Color(red: 0.93, green: 0.73, blue: 0.30)
    static let ok = Color(red: 0.24, green: 0.81, blue: 0.50)
    static let warn = Color(red: 0.94, green: 0.66, blue: 0.17)
    static let bad = Color(red: 1.0, green: 0.42, blue: 0.42)
}

struct ToastView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let toast = model.toast {
            HStack(spacing: 10) {
                Image(systemName: toast.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(toast.isError ? Theme.bad : Theme.ok)
                Text(toast.text).font(.subheadline)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(.regularMaterial, in: Capsule())
            .shadow(radius: 10, y: 4)
            .padding(.bottom, 24).padding(.horizontal, 16)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .id(toast.id)
            .task(id: toast.id) {
                try? await Task.sleep(for: .seconds(3))
                withAnimation { if model.toast == toast { model.toast = nil } }
            }
        }
    }
}
