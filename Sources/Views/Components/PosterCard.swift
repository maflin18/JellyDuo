import SwiftUI

/// Clean 16:9 landscape card tuned for iPhone Duo's outer and inner displays.
/// Strictly locks its aspect ratio inside `.aspectRatio(16 / 9, contentMode: .fit)` + `.overlay`
/// so vertical photos and non-16:9 thumbnails can never distort surrounding grids or carousels.
struct LandscapeMediaCard: View {
    @Environment(JellyfinClient.self) private var client
    let item: MediaItem
    var showsTwoLineTitle: Bool = false

    private var hasProgress: Bool {
        item.progressFraction > 0.01 && !item.isFolderItem && !item.isPhoto
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            DuoTheme.surface
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay {
                    CachedAsyncImage(url: client.landscapeImageURL(for: item, maxWidth: 800)) { image in
                        image
                            .resizable()
                            .scaledToFill()
                    } placeholder: {
                        placeholderIcon
                    }
                }
                .clipped()
                .overlay(alignment: .bottom) {
                    if hasProgress || (!item.isFolderItem && !item.isPhoto && item.formattedDuration != nil) {
                        LinearGradient(
                            colors: [.clear, .black.opacity(0.62)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 44)
                        .allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if let badgeIcon = topRightBadgeIcon {
                        Image(systemName: badgeIcon)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(isFavoriteHeartBadge ? Color.pink : Color.white)
                            .frame(width: 26, height: 26)
                            .background(.black.opacity(0.60), in: Circle())
                            .padding(7)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if !item.isFolderItem, !item.isPhoto, let duration = item.formattedDuration {
                        Text(duration)
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(.black.opacity(0.74), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .padding(.trailing, 7)
                            .padding(.bottom, hasProgress ? 11 : 7)
                    }
                }
                .overlay(alignment: .bottom) {
                    if hasProgress {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Rectangle()
                                    .fill(.white.opacity(0.26))
                                Rectangle()
                                    .fill(DuoTheme.accent)
                                    .frame(width: geo.size.width * item.progressFraction)
                            }
                        }
                        .frame(height: 3.5)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(DuoTheme.border, lineWidth: 0.75)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(item.Name)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(showsTwoLineTitle ? 2 : 1)
                    .multilineTextAlignment(.leading)

                if let subtitle = item.cardSubtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .contentShape(Rectangle())
    }

    private var isFavoriteHeartBadge: Bool {
        !item.isCollection && !item.isFolderItem && !item.isPhoto && item.UserData?.IsFavorite == true
    }

    private var topRightBadgeIcon: String? {
        if item.isCollection { return "rectangle.stack.fill" }
        if item.isFolderItem { return "folder.fill" }
        if item.isPhoto { return "photo.fill" }
        if item.UserData?.IsFavorite == true { return "heart.fill" }
        return nil
    }

    private var placeholderIcon: some View {
        Image(systemName: item.isFolderItem ? "folder.fill" : (item.isPhoto ? "photo" : "play.rectangle.fill"))
            .font(.title2)
            .foregroundStyle(.secondary.opacity(0.65))
    }
}

/// Unified interactive tile used across Home, Folders, Favorites, Collections, and Search:
/// - Folders & Series navigate on tap.
/// - Photos open the full-screen photo viewer on tap.
/// - Videos / Movies / Episodes play immediately on tap; long-press opens Details or toggles Favorite.
struct MediaItemTile: View {
    @Environment(JellyfinClient.self) private var client

    let item: MediaItem
    var showsTwoLineTitle: Bool = false
    let onPlay: (MediaItem) -> Void
    let onViewPhoto: (MediaItem) -> Void
    let onShowDetails: (MediaItem) -> Void
    var onFavoriteToggled: (() -> Void)? = nil

    var body: some View {
        Group {
            if item.isFolderItem || item.isSeries {
                NavigationLink(value: item) {
                    LandscapeMediaCard(item: item, showsTwoLineTitle: showsTwoLineTitle)
                }
                .buttonStyle(.plain)
            } else if item.isPhoto {
                Button {
                    onViewPhoto(item)
                } label: {
                    LandscapeMediaCard(item: item, showsTwoLineTitle: showsTwoLineTitle)
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    onPlay(item)
                } label: {
                    LandscapeMediaCard(item: item, showsTwoLineTitle: showsTwoLineTitle)
                }
                .buttonStyle(.plain)
            }
        }
        .contextMenu {
            if !item.isFolderItem && !item.isPhoto && !item.isSeries {
                Button {
                    onPlay(item)
                } label: {
                    Label(item.progressFraction > 0 ? "Resume Video" : "Play Video", systemImage: "play.fill")
                }

                Button {
                    onShowDetails(item)
                } label: {
                    Label("Video Details", systemImage: "info.circle")
                }
            } else if item.isPhoto {
                Button {
                    onViewPhoto(item)
                } label: {
                    Label("View Photo", systemImage: "photo")
                }

                Button {
                    onShowDetails(item)
                } label: {
                    Label("File Details", systemImage: "info.circle")
                }
            }

            let isFav = item.UserData?.IsFavorite == true
            Button {
                Task {
                    try? await client.toggleFavorite(itemId: item.Id, currentlyFavorite: isFav)
                    onFavoriteToggled?()
                }
            } label: {
                Label(isFav ? "Remove from Favorites" : "Add to Favorites", systemImage: isFav ? "heart.slash" : "heart")
            }
        }
    }
}

typealias PosterCard = LandscapeMediaCard
