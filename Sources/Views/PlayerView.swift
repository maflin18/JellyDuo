import SwiftUI
import AVKit
import Combine

struct PlayerView: View {
    @Environment(JellyfinClient.self) private var client
    @Environment(\.dismiss) private var dismiss

    let item: MediaItem
    var mediaSourceId: String? = nil
    var startFromBeginning: Bool = false

    @State private var player: AVPlayer?
    @State private var fallbackURL: URL?
    @State private var usedFallback = false
    @State private var errorMessage: String?
    @State private var isPlaying = true
    @State private var progressTimer: Task<Void, Never>?
    @State private var statusCancellable: AnyCancellable?
    @State private var rateCancellable: AnyCancellable?

    var body: some View {
        GeometryReader { proxy in
            let horizontalFold = activeHorizontalFold(in: proxy)

            if let fold = horizontalFold, fold.minY > 180, (proxy.size.height - fold.maxY) > 140 {
                // iPhone Duo Tabletop Pose: video cleanly fills the upper half above the hinge,
                // while tactile Liquid Glass playback controls rest comfortably on the lower half.
                VStack(spacing: 0) {
                    playerContent
                        .frame(maxWidth: .infinity)
                        .frame(height: fold.minY)
                        .clipped()

                    Spacer()
                        .frame(height: max(16, fold.height))

                    tabletopControlsDeck
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .background(.black)
            } else {
                ZStack(alignment: .topLeading) {
                    playerContent

                    Button {
                        stopAndDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.headline)
                            .frame(width: 40, height: 40)
                    }
                    .buttonStyle(.plain)
                    .liquidGlassCapsule(interactive: true)
                    .padding(.leading, max(16, proxy.safeAreaInsets.leading + 12))
                    .padding(.top, max(16, proxy.safeAreaInsets.top + 8))
                    .accessibilityLabel("Close Player")
                }
            }
        }
        .background(.black, ignoresSafeAreaEdges: .all)
        .duoDisableVerticalToolbar()
        .statusBarHidden(true)
        .task {
            await prepareAndPlay()
        }
        .onDisappear {
            cleanup()
        }
    }

    private func activeHorizontalFold(in proxy: GeometryProxy) -> CGRect? {
        if #available(iOS 27.1, *) {
            let activeFolds = proxy.reservedRegions(kind: .division)
            return activeFolds.first(where: { $0.isActive && $0.frame.width > $0.frame.height })?.frame
        }
        return nil
    }

    @ViewBuilder
    private var playerContent: some View {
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
                .tint(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.black)
        }
    }

    private var tabletopControlsDeck: some View {
        VStack(spacing: 18) {
            VStack(spacing: 4) {
                Text(item.Name)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                if let subtitle = item.cardSubtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            LiquidGlassGroup(spacing: 16) {
                HStack(spacing: 16) {
                    Button {
                        seekBy(-15)
                    } label: {
                        Image(systemName: "gobackward.15")
                            .font(.title3)
                            .frame(width: 52, height: 52)
                    }
                    .buttonStyle(.plain)
                    .liquidGlassCapsule(interactive: true)

                    Button {
                        togglePlayPause()
                    } label: {
                        Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                            .font(.title2)
                            .foregroundStyle(.white)
                            .frame(width: 64, height: 64)
                    }
                    .buttonStyle(.plain)
                    .liquidGlassTintedCapsule(DuoTheme.accent.opacity(0.82), interactive: true)

                    Button {
                        seekBy(15)
                    } label: {
                        Image(systemName: "goforward.15")
                            .font(.title3)
                            .frame(width: 52, height: 52)
                    }
                    .buttonStyle(.plain)
                    .liquidGlassCapsule(interactive: true)

                    Button {
                        stopAndDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.headline)
                            .frame(width: 48, height: 48)
                    }
                    .buttonStyle(.plain)
                    .liquidGlassCapsule(interactive: true)
                    .accessibilityLabel("Close Player")
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    private func togglePlayPause() {
        guard let player else { return }
        if player.timeControlStatus == .playing {
            player.pause()
            isPlaying = false
        } else {
            player.play()
            isPlaying = true
        }
    }

    private func seekBy(_ delta: Double) {
        guard let player else { return }
        let current = player.currentTime().seconds
        guard current.isFinite else { return }
        let target = max(0, current + delta)
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600))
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
        rateCancellable?.cancel()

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

        rateCancellable = avPlayer.publisher(for: \.timeControlStatus)
            .receive(on: DispatchQueue.main)
            .sink { status in
                isPlaying = (status == .playing)
            }

        if !startFromBeginning, let resumeTicks = item.UserData?.PlaybackPositionTicks, resumeTicks > 0 {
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
        rateCancellable?.cancel()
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
