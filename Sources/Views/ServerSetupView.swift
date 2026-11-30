import SwiftUI

struct ServerSetupView: View {
    @Environment(JellyfinClient.self) private var client
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var serverURL = "https://"
    @State private var username = ""
    @State private var password = ""
    @State private var isConnecting = false
    @State private var errorMessage: String?

    @State private var quickConnectCode: String?
    @State private var quickConnectTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 26) {
                    VStack(spacing: 10) {
                        Image(systemName: "play.tv.fill")
                            .font(.system(size: 52))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [Color(red: 0.56, green: 0.44, blue: 0.98), Color(red: 0.25, green: 0.72, blue: 1.0)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        Text("JellyDuo")
                            .font(.largeTitle.bold())
                        Text("Connect to your Jellyfin server")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 28)

                    VStack(spacing: 14) {
                        TextField("Server URL (e.g. https://videos.example.com)", text: $serverURL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .padding(14)
                            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                        TextField("Username", text: $username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(14)
                            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                        SecureField("Password", text: $password)
                            .padding(14)
                            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    if let quickConnectCode {
                        VStack(spacing: 8) {
                            Text("Quick Connect Code")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(quickConnectCode)
                                .font(.system(size: 32, weight: .bold, design: .monospaced))
                                .tracking(4)
                            Text("Approve this code in Jellyfin -> Settings -> Quick Connect")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity)
                        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    LiquidGlassGroup(spacing: 12) {
                        VStack(spacing: 12) {
                            Button {
                                Task { await connect() }
                            } label: {
                                HStack {
                                    if isConnecting {
                                        ProgressView()
                                            .tint(.white)
                                    } else {
                                        Image(systemName: "arrow.right.circle.fill")
                                        Text("Connect to Server")
                                            .fontWeight(.semibold)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                            }
                            .buttonStyle(.plain)
                            .liquidGlassCapsule(interactive: true)
                            .disabled(isConnecting || serverURL.isEmpty || username.isEmpty)

                            Button {
                                startQuickConnect()
                            } label: {
                                HStack {
                                    Image(systemName: "bolt.shield.fill")
                                    Text(quickConnectCode == nil ? "Use Quick Connect" : "Restart Quick Connect")
                                        .fontWeight(.medium)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                            }
                            .buttonStyle(.plain)
                            .liquidGlassCapsule(interactive: true)
                            .disabled(isConnecting || serverURL.isEmpty)
                        }
                    }
                }
                .frame(maxWidth: horizontalSizeClass == .regular ? 480 : .infinity)
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity)
            }
            .background(Color(red: 0.05, green: 0.05, blue: 0.08).ignoresSafeArea())
            .onDisappear {
                quickConnectTask?.cancel()
            }
        }
    }

    private func connect() async {
        quickConnectTask?.cancel()
        quickConnectCode = nil
        isConnecting = true
        errorMessage = nil
        defer { isConnecting = false }
        do {
            try await client.authenticate(serverURL: serverURL, username: username, password: password)
            await client.loadBoard()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func startQuickConnect() {
        quickConnectTask?.cancel()
        errorMessage = nil
        quickConnectTask = Task {
            do {
                let result = try await client.initiateQuickConnect(serverURL: serverURL)
                quickConnectCode = result.Code
                for _ in 0..<60 {
                    try await Task.sleep(for: .seconds(3))
                    guard !Task.isCancelled else { return }
                    if try await client.checkQuickConnect(secret: result.Secret) {
                        quickConnectCode = nil
                        await client.loadBoard()
                        return
                    }
                }
                errorMessage = "Quick Connect timed out. Tap to try again."
                quickConnectCode = nil
            } catch {
                if !Task.isCancelled {
                    errorMessage = error.localizedDescription
                    quickConnectCode = nil
                }
            }
        }
    }
}
