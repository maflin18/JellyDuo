import SwiftUI

/// Custom Home Screen mirroring the user's Jellyfin Home Screen Sections web layout:
/// Pure dark matte canvas, zero default hero/continue-watching clutter, and crisp
/// 16:9 landscape rows grouped by section (e.g., 2026, 2025, 2024...) with folder drill-down.
struct BoardView: View {
    @Environment(JellyfinClient.self) private var client
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var playingItem: MediaItem?
    @State private var viewingPhoto: MediaItem?

    private var horizontalPadding: CGFloat {
        horizontalSizeClass == .regular ? 24 : 16
    }

    private var cardWidth: CGFloat {
        horizontalSizeClass == .regular ? 276 : 210
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 28) {
                    if client.isLoadingHome && client.homeSections.isEmpty {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 280)
                    } else if client.homeSections.isEmpty {
                        ContentUnavailableView(
                            "No Home Sections Found",
                            systemImage: "square.grid.2x2",
                            description: Text(client.lastError ?? "Pull to refresh or browse Home Videos directly.")
                        )
                        .padding(.top, 80)
                    } else {
                        ForEach(client.homeSections) { section in
                            VStack(alignment: .leading, spacing: 12) {
                                HStack {
                                    Text(section.title)
                                        .font(horizontalSizeClass == .regular ? .title2.weight(.semibold) : .title3.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Spacer()
                                }
                                .padding(.horizontal, horizontalPadding)

                                ScrollView(.horizontal, showsIndicators: false) {
                                    LazyHStack(spacing: 16) {
                                        ForEach(section.items) { item in
                                            sectionCard(for: item)
                                        }
                                    }
                                    .padding(.horizontal, horizontalPadding)
                                }
                            }
                        }
                    }
                }
                .padding(.top, 8)
                .padding(.bottom, 36)
            }
            .background(Color(red: 0.05, green: 0.05, blue: 0.06).ignoresSafeArea())
            .navigationTitle("Polfliet Home Videos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    UserAvatarMenu()
                }
            }
            .navigationDestination(for: MediaItem.self) { item in
                if item.isFolderItem {
                    FolderBrowserView(folder: item)
                } else {
                    ItemDetailView(item: item)
                }
            }
            .fullScreenCover(item: $playingItem) { item in
                PlayerView(item: item)
            }
            .fullScreenCover(item: $viewingPhoto) { photo in
                PhotoViewerView(item: photo)
            }
            .refreshable {
                await client.loadHome()
            }
            .task {
                if client.homeSections.isEmpty {
                    await client.loadHome()
                }
            }
        }
    }

    @ViewBuilder
    private func sectionCard(for item: MediaItem) -> some View {
        if item.isPhoto {
            Button {
                viewingPhoto = item
            } label: {
                LandscapeMediaCard(item: item)
                    .frame(width: cardWidth)
            }
            .buttonStyle(.plain)
        } else {
            NavigationLink(value: item) {
                LandscapeMediaCard(item: item)
                    .frame(width: cardWidth)
            }
            .buttonStyle(.plain)
        }
    }
}

struct UserAvatarMenu: View {
    @Environment(JellyfinClient.self) private var client

    var body: some View {
        Menu {
            Text(client.username.isEmpty ? "Signed In" : client.username)
            Text(client.serverURLString)
            Divider()
            Button("Refresh Home") {
                Task { await client.loadHome() }
            }
            Button("Disconnect Server", role: .destructive) {
                client.signOut()
            }
        } label: {
            AsyncImage(url: client.userAvatarURL) { phase in
                if case .success(let image) = phase {
                    image
                        .resizable()
                        .scaledToFill()
                        .frame(width: 28, height: 28)
                        .clipShape(Circle())
                } else {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.title3)
                }
            }
        }
    }
}
