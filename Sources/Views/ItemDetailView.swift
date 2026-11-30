import SwiftUI

/// Stremio-inspired Detail View.
/// Adapts via `horizontalSizeClass`:
/// - Unfolded iPhone Duo (`.regular`): 2-pane side-by-side metadata + episodes/streams panel.
/// - Outer display (`.compact`): single scrollable column.
struct ItemDetailView: View {
    @Environment(JellyfinClient.self) private var client
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let item: MediaItem

    @State private var fullItem: MediaItem?
    @State private var seasons: [MediaItem] = []
    @State private var selectedSeasonId: String?
    @State private var episodes: [MediaItem] = []
    @State private var isFavorite: Bool = false
    @State private var playbackTarget: PlaybackTarget?

    struct PlaybackTarget: Identifiable {
        let id = UUID()
        let item: MediaItem
        let mediaSourceId: String?
    }

    private var activeItem: MediaItem { fullItem ?? item }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                backdropHeader

                if horizontalSizeClass == .regular {
                    HStack(alignment: .top, spacing: 28) {
                        metadataColumn
                            .frame(maxWidth: .infinity, alignment: .leading)

                        streamsOrEpisodesColumn
                            .frame(width: 340, alignment: .leading)
                    }
                    .padding(.horizontal, 24)
                } else {
                    VStack(alignment: .leading, spacing: 24) {
                        metadataColumn
                        streamsOrEpisodesColumn
                    }
                    .padding(.horizontal)
                }
            }
            .padding(.bottom, 40)
        }
        .background(Color(red: 0.05, green: 0.05, blue: 0.08).ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $playbackTarget) { target in
            PlayerView(item: target.item, mediaSourceId: target.mediaSourceId)
        }
        .task {
            await loadDetails()
        }
    }

    private var backdropHeader: some View {
        ZStack(alignment: .bottomLeading) {
            AsyncImage(url: client.backdropImageURL(for: activeItem, maxWidth: 1600)) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFill()
                default:
                    Color.white.opacity(0.06)
                }
            }
            .frame(height: horizontalSizeClass == .regular ? 320 : 240)
            .frame(maxWidth: .infinity)
            .clipped()
            .duoBackgroundExtension()
            .overlay(
                LinearGradient(
                    colors: [.clear, Color(red: 0.05, green: 0.05, blue: 0.08)],
                    startPoint: .center,
                    endPoint: .bottom
                )
            )

            VStack(alignment: .leading, spacing: 8) {
                Text(activeItem.Name)
                    .font(horizontalSizeClass == .regular ? .largeTitle.bold() : .title2.bold())

                HStack(spacing: 10) {
                    if let year = activeItem.ProductionYear {
                        Text(String(year))
                    }
                    if let runtime = activeItem.formattedRuntime {
                        Text("• \(runtime)")
                    }
                    if let rating = activeItem.OfficialRating {
                        Text(rating)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 4))
                    }
                    if let score = activeItem.CommunityRating, score > 0 {
                        Label(String(format: "%.1f", score), systemImage: "star.fill")
                            .foregroundStyle(.yellow)
                    }
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, horizontalSizeClass == .regular ? 24 : 16)
            .padding(.bottom, 12)
        }
    }

    private var metadataColumn: some View {
        VStack(alignment: .leading, spacing: 16) {
            LiquidGlassGroup(spacing: 10) {
                HStack(spacing: 10) {
                    if !activeItem.isSeries {
                        Button {
                            playbackTarget = PlaybackTarget(item: activeItem, mediaSourceId: activeItem.MediaSources?.first?.Id)
                        } label: {
                            Label(activeItem.progressFraction > 0 ? "Resume" : "Play", systemImage: "play.fill")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 20)
                                .padding(.vertical, 11)
                        }
                        .buttonStyle(.plain)
                        .liquidGlassCapsule(interactive: true)
                    } else if let firstEp = episodes.first {
                        Button {
                            playbackTarget = PlaybackTarget(item: firstEp, mediaSourceId: firstEp.MediaSources?.first?.Id)
                        } label: {
                            Label("Play \(firstEp.episodeCode ?? "Episode 1")", systemImage: "play.fill")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 20)
                                .padding(.vertical, 11)
                        }
                        .buttonStyle(.plain)
                        .liquidGlassCapsule(interactive: true)
                    }

                    Button {
                        Task {
                            try? await client.toggleFavorite(itemId: activeItem.Id, currentlyFavorite: isFavorite)
                            isFavorite.toggle()
                        }
                    } label: {
                        Image(systemName: isFavorite ? "heart.fill" : "heart")
                            .foregroundStyle(isFavorite ? .pink : .primary)
                            .padding(11)
                    }
                    .buttonStyle(.plain)
                    .liquidGlassCapsule(interactive: true)
                }
            }

            if let genres = activeItem.Genres, !genres.isEmpty {
                Text(genres.joined(separator: " • "))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            if let overview = activeItem.Overview, !overview.isEmpty {
                Text(overview)
                    .font(.body)
                    .foregroundStyle(.primary.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let cast = activeItem.People?.prefix(8), !cast.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Cast")
                        .font(.headline)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(Array(cast)) { person in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(person.Name)
                                        .font(.caption.weight(.semibold))
                                    if let role = person.Role, !role.isEmpty {
                                        Text(role)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var streamsOrEpisodesColumn: some View {
        if activeItem.isSeries {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Episodes")
                        .font(.headline)
                    Spacer()
                    if seasons.count > 1 {
                        Picker("Season", selection: $selectedSeasonId) {
                            ForEach(seasons) { season in
                                Text(season.Name).tag(Optional(season.Id))
                            }
                        }
                        .pickerStyle(.menu)
                        .onChange(of: selectedSeasonId) { _, newId in
                            if let newId {
                                Task { await loadEpisodes(seasonId: newId) }
                            }
                        }
                    }
                }

                LazyVStack(spacing: 10) {
                    ForEach(episodes) { ep in
                        Button {
                            playbackTarget = PlaybackTarget(item: ep, mediaSourceId: ep.MediaSources?.first?.Id)
                        } label: {
                            HStack(spacing: 12) {
                                AsyncImage(url: client.episodeThumbURL(for: ep, maxWidth: 320)) { phase in
                                    if case .success(let img) = phase {
                                        img.resizable().scaledToFill()
                                    } else {
                                        Color.white.opacity(0.08)
                                    }
                                }
                                .frame(width: 112, height: 64)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                                VStack(alignment: .leading, spacing: 4) {
                                    Text("\(ep.episodeCode ?? "") \(ep.Name)")
                                        .font(.subheadline.weight(.medium))
                                        .lineLimit(1)
                                    if let overview = ep.Overview, !overview.isEmpty {
                                        Text(overview)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "play.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(10)
                            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        } else if let sources = activeItem.MediaSources, !sources.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Available Streams")
                    .font(.headline)

                ForEach(sources) { source in
                    Button {
                        playbackTarget = PlaybackTarget(item: activeItem, mediaSourceId: source.Id)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(source.displayLabel)
                                    .font(.subheadline.weight(.semibold))
                                if let container = source.Container {
                                    Text("Jellyfin • \(container.uppercased())")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Image(systemName: "play.fill")
                                .foregroundStyle(Color(red: 0.56, green: 0.44, blue: 0.98))
                        }
                        .padding(14)
                        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func loadDetails() async {
        if let fetched = try? await client.fetchItemDetails(itemId: item.Id) {
            fullItem = fetched
            isFavorite = fetched.UserData?.IsFavorite ?? false
        }
        if item.isSeries {
            if let fetchedSeasons = try? await client.fetchSeasons(seriesId: item.Id) {
                seasons = fetchedSeasons
                if let first = fetchedSeasons.first {
                    selectedSeasonId = first.Id
                    await loadEpisodes(seasonId: first.Id)
                }
            }
        }
    }

    private func loadEpisodes(seasonId: String) async {
        episodes = (try? await client.fetchEpisodes(seriesId: item.Id, seasonId: seasonId)) ?? []
    }
}
