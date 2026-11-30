import SwiftUI

struct BoardView: View {
    @Environment(JellyfinClient.self) private var client
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var playingItem: MediaItem?
    @State private var showingSettings = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    if let hero = client.featuredItem {
                        heroBanner(for: hero)
                    }

                    if !client.resumeItems.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Continue Watching")
                                .font(.title3.bold())
                                .padding(.horizontal)

                            ScrollView(.horizontal, showsIndicators: false) {
                                LazyHStack(spacing: 14) {
                                    ForEach(client.resumeItems) { item in
                                        NavigationLink(value: item) {
                                            ContinueWatchingCard(item: item)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal)
                            }
                        }
                    }

                    ForEach(client.libraries) { library in
                        if let items = client.latestByLibrary[library.Id], !items.isEmpty {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Latest in \(library.Name)")
                                    .font(.title3.bold())
                                    .padding(.horizontal)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    LazyHStack(spacing: 14) {
                                        ForEach(items) { item in
                                            NavigationLink(value: item) {
                                                PosterCard(item: item)
                                                    .frame(width: horizontalSizeClass == .regular ? 156 : 128)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .padding(.horizontal)
                                }
                            }
                        }
                    }

                    if let error = client.lastError {
                        ContentUnavailableView("Couldn't Reach Jellyfin", systemImage: "wifi.exclamationmark", description: Text(error))
                            .padding(.top, 24)
                    }
                }
                .padding(.bottom, 32)
            }
            .background(Color(red: 0.05, green: 0.05, blue: 0.08).ignoresSafeArea())
            .navigationTitle("Board")
            .navigationBarTitleDisplayMode(.inline)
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

    @ViewBuilder
    private func heroBanner(for item: MediaItem) -> some View {
        let heroHeight: CGFloat = horizontalSizeClass == .regular ? 400 : 320

        ZStack(alignment: .bottomLeading) {
            AsyncImage(url: client.backdropImageURL(for: item, maxWidth: 1600)) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFill()
                default:
                    Color.white.opacity(0.06)
                }
            }
            .frame(height: heroHeight)
            .frame(maxWidth: .infinity)
            .clipped()
            .duoBackgroundExtension()
            .overlay(
                LinearGradient(
                    colors: [.clear, Color(red: 0.05, green: 0.05, blue: 0.08).opacity(0.65), Color(red: 0.05, green: 0.05, blue: 0.08)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            VStack(alignment: .leading, spacing: 10) {
                Text(item.SeriesName ?? item.Name)
                    .font(horizontalSizeClass == .regular ? .largeTitle.bold() : .title.bold())
                    .lineLimit(2)

                if let overview = item.Overview, !overview.isEmpty {
                    Text(overview)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(horizontalSizeClass == .regular ? 3 : 2)
                        .frame(maxWidth: 560, alignment: .leading)
                }

                // Liquid Glass floating control group (control layer only)
                LiquidGlassGroup(spacing: 10) {
                    HStack(spacing: 10) {
                        Button {
                            playingItem = item
                        } label: {
                            Label(item.progressFraction > 0 ? "Resume" : "Play", systemImage: "play.fill")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 18)
                                .padding(.vertical, 10)
                        }
                        .buttonStyle(.plain)
                        .liquidGlassCapsule(interactive: true)

                        NavigationLink(value: item) {
                            Label("Details", systemImage: "info.circle")
                                .font(.subheadline.weight(.medium))
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                        }
                        .buttonStyle(.plain)
                        .liquidGlassCapsule(interactive: true)
                    }
                }
                .padding(.top, 4)
            }
            .padding(.horizontal)
            .padding(.bottom, 16)
        }
    }
}
