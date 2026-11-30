import SwiftUI
import AVKit
import Combine

struct PlayerView: View {
    @Environment(JellyfinClient.self) private var client
    @Environment(\.dismiss) private var dismiss

    let item: MediaItem
    var mediaSourceId: String? = nil

    @State private var player: AVPlayer?
    @State private var fallbackURL: URL?
    @State private var usedFallback = false
    @State private var errorMessage: String?
    @State private var progressTimer: Task<Void, Never>?
    @State private var statusCancellable: AnyCancellable?

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let errorMessage {
                ContentUnavailableView(
                    "Playback Error",
                    systemImage: "exclamationmark.triangle.fill",
                    description: Text(errorMessage)
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.black)
            } else if let player {
                NativeVideoPlayer(player: player)
                    .ignoresSafeArea()
            } else {
                ProgressView("Loading video...")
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
        .task {
            await prepareAndPlay()
        }
        .onDisappear {
            cleanup()
        }
    }

    private func prepareAndPlay() async {
        let urls = await client.requestPlaybackURLs(for: item, mediaSourceId: mediaSourceId)
        fallbackURL = urls.fallback

        guard let primaryURL = urls.primary ?? urls.fallback else {
            errorMessage = "Could not build a playback URL for this video."
            return
        }
        loadPlayer(with: primaryURL)
    }

    private func loadPlayer(with url: URL) {
        statusCancellable?.cancel()

        let asset = AVURLAsset(
            url: url,
            options: ["AVURLAssetHTTPHeaderFieldsKey": client.playbackHeaders]
        )
        let playerItem = AVPlayerItem(asset: asset)

        statusCancellable = playerItem.publisher(for: \.status)
            .receive(on: DispatchQueue.main)
            .sink { status in
                if status == .failed {
                    if !usedFallback, let fb = fallbackURL, fb != url {
                        usedFallback = true
                        loadPlayer(with: fb)
                    } else {
                        errorMessage = playerItem.error?.localizedDescription ?? "This video format could not be played."
                    }
                }
            }

        let avPlayer = AVPlayer(playerItem: playerItem)
        avPlayer.allowsExternalPlayback = true

        if let resumeTicks = item.UserData?.PlaybackPositionTicks, resumeTicks > 0 {
            let seconds = Double(resumeTicks) / 10_000_000.0
            avPlayer.seek(to: CMTime(seconds: seconds, preferredTimescale: 600))
        }

        self.player = avPlayer
        avPlayer.play()

        progressTimer?.cancel()
        progressTimer = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                guard !Task.isCancelled else { break }
                let sec = avPlayer.currentTime().seconds
                if sec.isFinite && sec > 0 {
                    await client.reportProgress(
                        itemId: item.Id,
                        positionSeconds: sec,
                        isPaused: avPlayer.timeControlStatus != .playing
                    )
                }
            }
        }
    }

    private func cleanup() {
        statusCancellable?.cancel()
        progressTimer?.cancel()
        if let player {
            let currentSeconds = player.currentTime().seconds
            player.pause()
            Task {
                await client.reportProgress(
                    itemId: item.Id,
                    positionSeconds: currentSeconds.isFinite ? currentSeconds : 0,
                    isPaused: true,
                    stopped: true
                )
            }
        }
    }

    private func stopAndDismiss() {
        cleanup()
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
