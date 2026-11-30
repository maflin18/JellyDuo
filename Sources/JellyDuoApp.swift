import SwiftUI
import AVFoundation

@main
struct JellyDuoApp: App {
    @State private var client = JellyfinClient()

    init() {
        configureAudioSession()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(client)
                .preferredColorScheme(.dark)
                .tint(Color(red: 0.56, green: 0.44, blue: 0.98))
        }
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, policy: .longFormVideo)
        try? session.setActive(true)
    }
}
