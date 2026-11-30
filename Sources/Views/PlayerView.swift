import SwiftUI
import AVKit

struct PlayerView: View {
    @Environment(JellyfinClient.self) private var client
    @Environment(\.dismiss) private var dismiss

    let item: MediaItem
    var mediaSourceId: String? = nil

    @State private var player: AVPlayer?
    @State private var progressTimer: Task<Void, Never>?

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let player {
                NativeVideoPlayer(player: player)
                    .ignoresSafeArea()
            } else {
                ProgressView("Loading stream...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.black)
            }

            Button {
                stopAndDismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.headline)
                    .padding(12)
            }
            .buttonStyle(.plain)
            .liquidGlassCapsule(interactive: true)
            .padding()
        }
        .background(.black, ignoresSafeAreaEdges: .all)
        .statusBarHidden(true)
        .onAppear {
            startPlayback()
        }
        .onDisappear {
            progressTimer?.cancel()
            if let player {
                let currentSeconds = player.currentTime().seconds
                player.pause()
                Task {
                    await client.reportProgress(itemId: item.Id, positionSeconds: currentSeconds.isFinite ? currentSeconds : 0, isPaused: true, stopped: true)
                }
            }
        }
    }

    private func startPlayback() {
        guard let url = client.streamURL(for: item, mediaSourceId: mediaSourceId, preferHLS: true) else { return }
        let avPlayer = AVPlayer(url: url)
        avPlayer.allowsExternalPlayback = true

        if let resumeTicks = item.UserData?.PlaybackPositionTicks, resumeTicks > 0 {
            let seconds = Double(resumeTicks) / 10_000_000.0
            avPlayer.seek(to: CMTime(seconds: seconds, preferredTimescale: 600))
        }

        self.player = avPlayer
        avPlayer.play()

        progressTimer = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                guard !Task.isCancelled else { break }
                let sec = avPlayer.currentTime().seconds
                if sec.isFinite {
                    await client.reportProgress(
                        itemId: item.Id,
                        positionSeconds: sec,
                        isPaused: avPlayer.timeControlStatus != .playing
                    )
                }
            }
        }
    }

    private func stopAndDismiss() {
        progressTimer?.cancel()
        player?.pause()
        dismiss()
    }
}

private struct NativeVideoPlayer: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.allowsPictureInPicturePlayback = true
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        controller.showsPlaybackControls = true
        return controller
    }

    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {
        if uiViewController.player !== player {
            uiViewController.player = player
        }
    }
}
