import SwiftUI

struct BoardView: View {
    @Environment(JellyfinClient.self) private var client
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var playingItem: MediaItem?
    @State private var viewingPhoto: MediaItem?
    @State private var detailItem: MediaItem?
    @State private var expandedSection: ResolvedHomeSection?
    @State private var safeWidth: CGFloat = 382

    private var horizontalPadding: CGFloat {
        DuoMetrics.horizontalPadding(for: safeWidth)
    }

    private var rowSpacing: CGFloat {
        safeWidth >= 600 ? 16 : 12
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: safeWidth >= 600 ? 28 : 22) {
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
                            sectionRow(section)
                        }
                    }
                }
                .padding(.top, 6)
                .padding(.bottom, 36)
            }
            .measureClearWidth($safeWidth)
            .background(DuoTheme.background.ignoresSafeArea())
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
            .navigationDestination(item: $detailItem) { item in
                ItemDetailView(item: item)
            }
            .navigationDestination(item: $expandedSection) { section in
                SectionGridView(section: section)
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
    private func sectionRow(_ section: ResolvedHomeSection) -> some View {
        let isFeatured = isFeaturedSection(section)
        let cardWidth = DuoMetrics.carouselCardWidth(for: safeWidth, isFeatured: isFeatured)

        VStack(alignment: .leading, spacing: 11) {
            Button {
                expandedSection = section
            } label: {
                HStack(spacing: 8) {
                    Text(section.title)
                        .font(horizontalSizeClass == .regular ? .title2.weight(.semibold) : .title3.weight(.semibold))
                        .foregroundStyle(.primary)

                    Text("\(section.items.count)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(DuoTheme.surface, in: Capsule())

                    Spacer(minLength: 8)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, horizontalPadding)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: rowSpacing) {
                    ForEach(section.items) { item in
                        MediaItemTile(
                            item: item,
                            onPlay: { playingItem = $0 },
                            onViewPhoto: { viewingPhoto = $0 },
                            onShowDetails: { detailItem = $0 },
                            onFavoriteToggled: { Task { await client.loadHome() } }
                        )
                        .frame(width: cardWidth)
                    }
                }
            }
            .contentMargins(.horizontal, horizontalPadding, for: .scrollContent)
        }
    }

    private func isFeaturedSection(_ section: ResolvedHomeSection) -> Bool {
        let key = (section.sectionType + " " + section.title).lowercased()
        return key.contains("resume") || key.contains("continue")
    }
}

/// Full-grid view opened when tapping any Home section header (e.g., "2026" or "Continue Watching").
struct SectionGridView: View {
    @Environment(JellyfinClient.self) private var client

    let section: ResolvedHomeSection

    @State private var playingItem: MediaItem?
    @State private var viewingPhoto: MediaItem?
    @State private var detailItem: MediaItem?
    @State private var safeWidth: CGFloat = 382

    var body: some View {
        ScrollView {
            DuoAdaptiveGrid(items: section.items, safeWidth: safeWidth) { item in
                MediaItemTile(
                    item: item,
                    showsTwoLineTitle: true,
                    onPlay: { playingItem = $0 },
                    onViewPhoto: { viewingPhoto = $0 },
                    onShowDetails: { detailItem = $0 },
                    onFavoriteToggled: { Task { await client.loadHome() } }
                )
            }
            .padding(.vertical, 14)
        }
        .measureClearWidth($safeWidth)
        .background(DuoTheme.background.ignoresSafeArea())
        .navigationTitle(section.title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $detailItem) { item in
            ItemDetailView(item: item)
        }
        .fullScreenCover(item: $playingItem) { item in
            PlayerView(item: item)
        }
        .fullScreenCover(item: $viewingPhoto) { photo in
            PhotoViewerView(item: photo)
        }
    }
}

struct UserAvatarMenu: View {
    @Environment(JellyfinClient.self) private var client

    var body: some View {
        Menu {
            Section(client.username.isEmpty ? "Signed In" : client.username) {
                Text(client.serverURLString)
            }
            Button {
                Task { await client.loadHome() }
            } label: {
                Label("Refresh Home", systemImage: "arrow.clockwise")
            }
            Divider()
            Button(role: .destructive) {
                client.signOut()
            } label: {
                Label("Disconnect Server", systemImage: "rectangle.portrait.and.arrow.right")
            }
        } label: {
            CachedAsyncImage(url: client.userAvatarURL) { image in
                image
                    .resizable()
                    .scaledToFill()
                    .frame(width: 28, height: 28)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(0.22), lineWidth: 0.75))
            } placeholder: {
                Label("Account", systemImage: "person.crop.circle.fill")
                    .labelStyle(.iconOnly)
                    .font(.title3)
            }
        }
        .accessibilityLabel("Account")
    }
}
