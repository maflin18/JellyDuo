import SwiftUI

/// Nuvio-inspired crisp poster card.
/// Keeps content surfaces clean and sharp—Liquid Glass stays on the control/navigation layer.
struct PosterCard: View {
    @Environment(JellyfinClient.self) private var client
    let item: MediaItem

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ZStack(alignment: .topTrailing) {
                AsyncImage(url: client.primaryImageURL(for: item)) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    case .failure:
                        placeholder
                    default:
                        placeholder.opacity(0.55)
                    }
                }
                .aspectRatio(item.isVideo ? 16 / 10 : 2 / 3, contentMode: .fill)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(.white.opacity(0.09), lineWidth: 0.75)
                )

                if let rating = item.CommunityRating, rating > 0 {
                    HStack(spacing: 3) {
                        Image(systemName: "star.fill")
                            .font(.system(size: 9))
                            .foregroundStyle(.yellow)
                        Text(String(format: "%.1f", rating))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(.black.opacity(0.75), in: Capsule())
                    .padding(6)
                }
            }

            Text(item.Name)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)

            HStack(spacing: 6) {
                if let year = item.ProductionYear {
                    Text(String(year))
                }
                if let runtime = item.formattedRuntime {
                    Text(runtime)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(
                colors: [Color.white.opacity(0.09), Color.white.opacity(0.03)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Image(systemName: item.isSeries ? "tv" : "film")
                .font(.title2)
                .foregroundStyle(.secondary)
        }
    }
}

struct ContinueWatchingCard: View {
    @Environment(JellyfinClient.self) private var client
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let item: MediaItem

    private var cardWidth: CGFloat {
        horizontalSizeClass == .regular ? 280 : 232
    }

    private var cardHeight: CGFloat {
        cardWidth * 9 / 16
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ZStack(alignment: .bottomLeading) {
                AsyncImage(url: client.landscapeImageURL(for: item, maxWidth: 800)) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    default:
                        LinearGradient(
                            colors: [Color.white.opacity(0.1), Color.white.opacity(0.04)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .overlay(
                            Image(systemName: "play.rectangle.fill")
                                .font(.title2)
                                .foregroundStyle(.secondary)
                        )
                    }
                }
                .frame(width: cardWidth, height: cardHeight)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.82)],
                        startPoint: .center,
                        endPoint: .bottom
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(.white.opacity(0.09), lineWidth: 0.75)
                )

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        if let code = item.episodeCode {
                            Text(code)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.white.opacity(0.9))
                        }
                        Spacer()
                        if let remaining = item.remainingFormatted {
                            Text(remaining)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.white.opacity(0.8))
                        }
                    }

                    ProgressView(value: item.progressFraction)
                        .tint(Color(red: 0.56, green: 0.44, blue: 0.98))
                }
                .padding(10)
            }

            Text(item.SeriesName ?? item.Name)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)

            if item.isEpisode {
                Text(item.Name)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(width: cardWidth)
    }
}
