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

    @FocusState private var focusedField: Field?

    private enum Field {
        case serverURL
        case username
        case password
    }

    private var canConnect: Bool {
        let trimmedURL = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        return !isConnecting && trimmedURL.count > 8 && !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: horizontalSizeClass == .regular ? 26 : 20) {
                    VStack(spacing: 8) {
                        Image(systemName: "play.tv.fill")
                            .font(.system(size: horizontalSizeClass == .regular ? 56 : 46))
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [DuoTheme.accent, DuoTheme.accentSecondary],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        Text("JellyDuo")
                            .font(horizontalSizeClass == .regular ? .largeTitle.bold() : .title.bold())
                        Text("Connect to your Jellyfin server")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, horizontalSizeClass == .regular ? 36 : 16)

                    VStack(spacing: 12) {
                        TextField("Server URL (e.g. https://videos.example.com)", text: $serverURL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .textContentType(.URL)
                            .submitLabel(.next)
                            .focused($focusedField, equals: .serverURL)
                            .onSubmit { focusedField = .username }
                            .padding(14)
                            .background(DuoTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(focusedField == .serverURL ? DuoTheme.accent.opacity(0.6) : DuoTheme.border, lineWidth: 1)
                            )

                        TextField("Username", text: $username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .textContentType(.username)
                            .submitLabel(.next)
                            .focused($focusedField, equals: .username)
                            .onSubmit { focusedField = .password }
                            .padding(14)
                            .background(DuoTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(focusedField == .username ? DuoTheme.accent.opacity(0.6) : DuoTheme.border, lineWidth: 1)
                            )

                        SecureField("Password", text: $password)
                            .textContentType(.password)
                            .submitLabel(.go)
                            .focused($focusedField, equals: .password)
                            .onSubmit {
                                if canConnect {
                                    Task { await connect() }
                                }
                            }
                            .padding(14)
                            .background(DuoTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(focusedField == .password ? DuoTheme.accent.opacity(0.6) : DuoTheme.border, lineWidth: 1)
                            )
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
                        .background(DuoTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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
                                focusedField = nil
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
                                .foregroundStyle(canConnect ? .white : .secondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                            }
                            .buttonStyle(.plain)
                            .liquidGlassTintedCapsule(
                                canConnect ? DuoTheme.accent.opacity(0.85) : Color.white.opacity(0.08),
                                interactive: true
                            )
                            .disabled(!canConnect)

                            Button {
                                focusedField = nil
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
                            .disabled(isConnecting || serverURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                }
                .frame(maxWidth: horizontalSizeClass == .regular ? 460 : .infinity)
                .padding(.horizontal, horizontalSizeClass == .regular ? 24 : 18)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(DuoTheme.background.ignoresSafeArea())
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
            await client.loadHome()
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
                        await client.loadHome()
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
