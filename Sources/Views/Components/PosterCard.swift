import SwiftUI

/// Clean 16:9 landscape card modeled directly after the user's custom Jellyfin web layout:
/// crisp thumbnail, subtle top-right type badge (folder / photo / collection), optional
/// video duration & progress bar, and clean left-aligned title below.
struct LandscapeMediaCard: View {
    @Environment(JellyfinClient.self) private var client
    let item: MediaItem

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                Color.white.opacity(0.06)

                AsyncImage(url: client.landscapeImageURL(for: item, maxWidth: 800)) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    case .failure:
                        placeholderIcon
                    default:
                        placeholderIcon.opacity(0.45)
                    }
                }
            }
            .aspectRatio(16 / 9, contentMode: .fill)
            .clipped()
            .overlay(alignment: .topTrailing) {
                if let badgeIcon = topRightBadgeIcon {
                    Image(systemName: badgeIcon)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(.black.opacity(0.62), in: Circle())
                        .padding(8)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if !item.isFolderItem, !item.isPhoto, let duration = item.formattedDuration {
                    Text(duration)
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .padding(8)
                }
            }
            .overlay(alignment: .bottom) {
                if item.progressFraction > 0 {
                    ProgressView(value: item.progressFraction)
                        .tint(Color(red: 0.56, green: 0.44, blue: 0.98))
                        .padding(.horizontal, 8)
                        .padding(.bottom, 6)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(.white.opacity(0.08), lineWidth: 0.75)
            )

            Text(item.Name)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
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
            .foregroundStyle(.secondary)
    }
}

/// Kept as an alias so any grid/detail references stay clean.
typealias PosterCard = LandscapeMediaCard
