import SwiftUI

struct ServerSetupView: View {
    @Environment(JellyfinClient.self) private var client
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var serverURL = "http://192.168.1.100:8096"
    @State private var username = ""
    @State private var password = ""
    @State private var isConnecting = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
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
                    .padding(.top, 32)

                    VStack(spacing: 14) {
                        TextField("Server URL (e.g. https://jellyfin.yourdomain.com)", text: $serverURL)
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

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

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
                }
                .frame(maxWidth: horizontalSizeClass == .regular ? 480 : .infinity)
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity)
            }
            .background(Color(red: 0.05, green: 0.05, blue: 0.08).ignoresSafeArea())
        }
    }

    private func connect() async {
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
}
