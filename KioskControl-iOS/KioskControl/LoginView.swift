import SwiftUI

struct LoginView: View {
    @Environment(AppModel.self) private var model
    @State private var server = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?
    @FocusState private var focus: Field?
    enum Field { case server, password }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.navy, Color(red: 0.11, green: 0.18, blue: 0.27)],
                           startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 28) {
                    VStack(spacing: 14) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 26, style: .continuous)
                                .fill(Theme.accent.gradient)
                                .frame(width: 88, height: 88)
                            Image(systemName: "rectangle.and.hand.point.up.left.filled")
                                .font(.system(size: 40, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        Text("Kiosk Control").font(.largeTitle.bold()).foregroundStyle(.white)
                        Text("Monitor and manage your room tablets.")
                            .foregroundStyle(.white.opacity(0.65))
                    }
                    .padding(.top, 60)

                    VStack(spacing: 12) {
                        field(icon: "server.rack") {
                            TextField("Server", text: $server)
                                .textContentType(.URL).keyboardType(.URL)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                                .focused($focus, equals: .server)
                                .submitLabel(.next)
                                .onSubmit { focus = .password }
                        }
                        field(icon: "lock.fill") {
                            SecureField("Password", text: $password)
                                .textContentType(.password)
                                .focused($focus, equals: .password)
                                .submitLabel(.go)
                                .onSubmit(signIn)
                        }
                        if let error {
                            Label(error, systemImage: "exclamationmark.circle.fill")
                                .font(.footnote).foregroundStyle(Theme.bad)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Button(action: signIn) {
                            HStack {
                                if busy { ProgressView().tint(.white) }
                                Text(busy ? "Signing in…" : "Sign in").fontWeight(.semibold)
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 14)
                        }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.roundedRectangle(radius: 14))
                        .disabled(busy || password.isEmpty || server.isEmpty)
                        .padding(.top, 4)
                    }
                    .padding(20)
                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
                .padding(.horizontal, 20)
                .frame(maxWidth: 460)
                .frame(maxWidth: .infinity)
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            if server.isEmpty { server = model.server }
            focus = .password
        }
    }

    private func field<Content: View>(icon: String, @ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(.white.opacity(0.5)).frame(width: 20)
            content()
        }
        .padding(14)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func signIn() {
        guard !busy, !password.isEmpty else { return }
        busy = true
        error = nil
        Task {
            do {
                try await model.signIn(server: server, password: password)
            } catch {
                self.error = (error as? LocalizedError)?.errorDescription ?? "Can't reach the server."
                UINotificationFeedbackGenerator().notificationOccurred(.error)
            }
            busy = false
        }
    }
}
