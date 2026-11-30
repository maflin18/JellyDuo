import SwiftUI

struct BoardView: View {
    @Environment(JellyfinClient.self) private var client
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var playingItem: MediaItem?
    @State private var selectedHeroIndex = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    if !client.featuredItems.isEmpty {
                        heroCarousel
                    }

                    if !client.resumeItems.isEmpty {
                        VStack(alignment: .leading, spacing: 14) {
                            sectionHeader(title: "Continue Watching")

                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(spacing: 16) {
                                    ForEach(client.resumeItems) { item in
                                        NavigationLink(value: item) {
                                            ContinueWatchingCard(item: item)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, horizontalPadding)
                            }
                        }
                    }

                    ForEach(client.libraries) { library in
                        if let items = client.latestByLibrary[library.Id], !items.isEmpty {
                            VStack(alignment: .leading, spacing: 14) {
                                sectionHeader(title: library.Name)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    LazyHStack(spacing: 16) {
                                        ForEach(items) { item in
                                            NavigationLink(value: item) {
                                                PosterCard(item: item)
                                                    .frame(width: posterWidth(for: item))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.horizontal, horizontalPadding)
                                }
                            }
                        }
                    }

                    if let error = client.lastError {
                        ContentUnavailableView("Couldn't Reach Jellyfin", systemImage: "wifi.exclamationmark", description: Text(error))
                            .padding(.top, 24)
                    }
                }
                .padding(.bottom, 40)
            }
            .ignoresSafeArea(edges: .top)
            .background(Color(red: 0.04, green: 0.04, blue: 0.07).ignoresSafeArea())
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Text("Signed in as \(client.username)")
                        Text(client.serverURLString)
                        Divider()
                        Button("Refresh Board") {
                            Task { await client.loadBoard() }
                        }
                        Button("Disconnect Server", role: .destructive) {
                            client.signOut()
                        }
                    } label: {
                        Image(systemName: "person.crop.circle")
                    }
                }
            }
            .navigationDestination(for: MediaItem.self) { item in
                ItemDetailView(item: item)
            }
            .fullScreenCover(item: $playingItem) { item in
                PlayerView(item: item)
            }
            .refreshable {
                await client.loadBoard()
            }
            .task {
                if client.libraries.isEmpty {
                    await client.loadBoard()
                }
            }
        }
    }

    private var horizontalPadding: CGFloat {
        horizontalSizeClass == .regular ? 24 : 16
    }

    private func posterWidth(for item: MediaItem) -> CGFloat {
        if item.isVideo {
            return horizontalSizeClass == .regular ? 240 : 196
        }
        return horizontalSizeClass == .regular ? 162 : 126
    }

    private func sectionHeader(title: String) -> some View {
        Text(title)
            .font(horizontalSizeClass == .regular ? .title2.bold() : .title3.bold())
            .padding(.horizontal, horizontalPadding)
    }

    @ViewBuilder
    private var heroCarousel: some View {
        let heroHeight: CGFloat = horizontalSizeClass == .regular ? 460 : 380

        TabView(selection: $selectedHeroIndex) {
            ForEach(Array(client.featuredItems.enumerated()), id: \.element.Id) { idx, item in
                heroSlide(for: item, height: heroHeight)
                    .tag(idx)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .automatic))
        .frame(height: heroHeight)
    }

    @ViewBuilder
    private func heroSlide(for item: MediaItem, height: CGFloat) -> some View {
        ZStack(alignment: .bottomLeading) {
            AsyncImage(url: client.backdropImageURL(for: item, maxWidth: 1800)) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFill()
                default:
                    LinearGradient(
                        colors: [Color(red: 0.14, green: 0.11, blue: 0.24), Color(red: 0.04, green: 0.04, blue: 0.07)],
                        startPoint: .topTrailing,
                        endPoint: .bottomLeading
                    )
                }
            }
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .clipped()
            .duoBackgroundExtension()
            .overlay(
                LinearGradient(
                    colors: [
                        Color.black.opacity(0.25),
                        Color(red: 0.04, green: 0.04, blue: 0.07).opacity(0.45),
                        Color(red: 0.04, green: 0.04, blue: 0.07)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(item.`Type`.uppercased())
                        .font(.caption2.weight(.bold))
                        .tracking(1)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.white.opacity(0.16), in: Capsule())

                    if let year = item.ProductionYear {
                        Text(String(year))
                    }
                    if let runtime = item.formattedRuntime {
                        Text("• \(runtime)")
                    }
                    if let score = item.CommunityRating, score > 0 {
                        Label(String(format: "%.1f", score), systemImage: "star.fill")
                            .foregroundStyle(.yellow)
                    }
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.white.opacity(0.85))

                Text(item.SeriesName ?? item.Name)
                    .font(horizontalSizeClass == .regular ? .system(size: 36, weight: .bold) : .title.bold())
                    .lineLimit(2)

                if let overview = item.Overview, !overview.isEmpty {
                    Text(overview)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(horizontalSizeClass == .regular ? 3 : 2)
                        .frame(maxWidth: 560, alignment: .leading)
                }

                // Liquid Glass floating controls on the control layer only
                LiquidGlassGroup(spacing: 10) {
                    HStack(spacing: 10) {
                        Button {
                            playingItem = item
                        } label: {
                            Label(item.progressFraction > 0 ? "Resume" : "Play", systemImage: "play.fill")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 22)
                                .padding(.vertical, 11)
                        }
                        .buttonStyle(.plain)
                        .liquidGlassCapsule(interactive: true)

                        NavigationLink(value: item) {
                            Label("Details", systemImage: "info.circle")
                                .font(.subheadline.weight(.medium))
                                .padding(.horizontal, 18)
                                .padding(.vertical, 11)
                        }
                        .buttonStyle(.plain)
                        .liquidGlassCapsule(interactive: true)
                    }
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, horizontalPadding)
            .padding(.bottom, 34)
        }
    }
}
