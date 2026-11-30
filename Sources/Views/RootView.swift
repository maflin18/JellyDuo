import SwiftUI

struct RootView: View {
    @Environment(JellyfinClient.self) private var client

    var body: some View {
        Group {
            if client.isAuthenticated {
                MainTabView()
            } else {
                ServerSetupView()
            }
        }
        .animation(.smooth, value: client.isAuthenticated)
    }
}
