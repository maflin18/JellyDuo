import SwiftUI

/// Adaptive Detail View tuned for iPhone Duo:
/// - Open inner landscape & book pose (`clearWidth >= 740`): fold-aligned 2-pane split so no text crosses the crease.
/// - Open inner portrait (`669pt`), Closed outer display (`382pt`), and Split View: generous single column.
struct ItemDetailView: View {
    @Environment(JellyfinClient.self) private var client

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
        var startFromBeginning: Bool = false
    }

    private var activeItem: MediaItem { fullItem ?? item }

    var body: some View {
        GeometryReader { proxy in
            let clearWidth = max(260, proxy.size.width)
            let horizontalPadding = DuoMetrics.horizontalPadding(for: clearWidth)
            let isTwoPane = clearWidth >= 740
            let backdropHeight: CGFloat = isTwoPane ? 310 : (clearWidth >= 540 ? 290 : 230)
            let verticalFold = verticalDivisionFrame(in: proxy)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    backdropHeader(
                        height: backdropHeight,
                        horizontalPadding: horizontalPadding,
                        isLargeTitle: clearWidth >= 540
                    )

                    if isTwoPane {
                        twoPaneContent(
                            clearWidth: clearWidth,
                            horizontalPadding: horizontalPadding,
                            verticalFold: verticalFold
                        )
                    } else {
                        VStack(alignment: .leading, spacing: 24) {
                            metadataColumn
                            streamsOrEpisodesColumn
                        }
                        .padding(.horizontal, horizontalPadding)
                    }
                }
                .padding(.bottom, 44)
            }
            .ignoresSafeArea(edges: .top)
        }
        .background(DuoTheme.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .fullScreenCover(item: $playbackTarget) { target in
            PlayerView(
                item: target.item,
                mediaSourceId: target.mediaSourceId,
                startFromBeginning: target.startFromBeginning
            )
        }
        .task {
            await loadDetails()
        }
    }

    private func verticalDivisionFrame(in proxy: GeometryProxy) -> CGRect? {
        if #available(iOS 27.1, *) {
            let folds = proxy.reservedRegions(kind: .division, options: [.includeInactive])
            return folds.first(where: { $0.frame.height > $0.frame.width })?.frame
        }
        return nil
    }

    @ViewBuilder
    private func twoPaneContent(clearWidth: CGFloat, horizontalPadding: CGFloat, verticalFold: CGRect?) -> some View {
        let usableWidth = max(400, clearWidth - horizontalPadding * 2)
        let gutter: CGFloat = {
            if let fold = verticalFold {
                return max(32, fold.width)
            }
            return 32
        }()
        let leadingColumnWidth: CGFloat = {
            if let fold = verticalFold {
                let beforeFold = fold.minX - horizontalPadding
                if beforeFold >= 280 && (usableWidth - beforeFold - gutter) >= 240 {
                    return beforeFold
                }
            }
            return (usableWidth - gutter) * 0.54
        }()

        HStack(alignment: .top, spacing: gutter) {
            metadataColumn
                .frame(width: leadingColumnWidth, alignment: .leading)

            streamsOrEpisodesColumn
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, horizontalPadding)
    }

    private func backdropHeader(height: CGFloat, horizontalPadding: CGFloat, isLargeTitle: Bool) -> some View {
        DuoTheme.surface
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay {
                CachedAsyncImage(url: client.backdropImageURL(for: activeItem, maxWidth: 1600)) { image in
                    image
                        .resizable()
                        .scaledToFill()
                } placeholder: {
                    Color.clear
                }
            }
            .clipped()
            .overlay(alignment: .top) {
                LinearGradient(
                    colors: [.black.opacity(0.45), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 84)
                .allowsHitTesting(false)
            }
            .overlay(alignment: .bottom) {
                LinearGradient(
                    colors: [.clear, DuoTheme.background.opacity(0.82), DuoTheme.background],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: height * 0.72)
                .allowsHitTesting(false)
            }
            .duoBackgroundExtension()
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(activeItem.Name)
                        .font(isLargeTitle ? .largeTitle.bold() : .title2.bold())
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)

                    metadataFactsRow
                }
                .padding(.horizontal, horizontalPadding)
                .padding(.bottom, 12)
            }
    }

    private var metadataFactsRow: some View {
        HStack(spacing: 8) {
            if let date = activeItem.formattedRecordedDate {
                Text(date)
            } else if let year = activeItem.ProductionYear {
                Text(String(year))
            }

            if let runtime = activeItem.formattedRuntime {
                Text("• \(runtime)")
            }

            if let resolution = activeItem.videoResolutionBadge {
                Text(resolution)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            }

            if let rating = activeItem.OfficialRating {
                Text(rating)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            }

            if let score = activeItem.CommunityRating, score > 0 {
                Label(String(format: "%.1f", score), systemImage: "star.fill")
                    .foregroundStyle(.yellow)
            }
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(.secondary)
    }

    private var metadataColumn: some View {
        VStack(alignment: .leading, spacing: 16) {
            LiquidGlassGroup(spacing: 10) {
                HStack(spacing: 10) {
                    if !activeItem.isSeries {
                        Button {
                            playbackTarget = PlaybackTarget(item: activeItem, mediaSourceId: activeItem.MediaSources?.first?.Id)
                        } label: {
                            Label(activeItem.progressFraction > 0.01 ? "Resume" : "Play", systemImage: "play.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 11)
                        }
                        .buttonStyle(.plain)
                        .liquidGlassTintedCapsule(DuoTheme.accent.opacity(0.82), interactive: true)

                        if activeItem.progressFraction > 0.01 {
                            Button {
                                playbackTarget = PlaybackTarget(
                                    item: activeItem,
                                    mediaSourceId: activeItem.MediaSources?.first?.Id,
                                    startFromBeginning: true
                                )
                            } label: {
                                Label("Start Over", systemImage: "arrow.counterclockwise")
                                    .font(.subheadline.weight(.medium))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 11)
                            }
                            .buttonStyle(.plain)
                            .liquidGlassCapsule(interactive: true)
                        }
                    } else if let firstEp = episodes.first {
                        Button {
                            playbackTarget = PlaybackTarget(item: firstEp, mediaSourceId: firstEp.MediaSources?.first?.Id)
                        } label: {
                            Label("Play \(firstEp.episodeCode ?? "Episode 1")", systemImage: "play.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 11)
                        }
                        .buttonStyle(.plain)
                        .liquidGlassTintedCapsule(DuoTheme.accent.opacity(0.82), interactive: true)
                    }

                    Button {
                        Task {
                            try? await client.toggleFavorite(itemId: activeItem.Id, currentlyFavorite: isFavorite)
                            isFavorite.toggle()
                        }
                    } label: {
                        Image(systemName: isFavorite ? "heart.fill" : "heart")
                            .foregroundStyle(isFavorite ? .pink : .primary)
                            .frame(width: 42, height: 42)
                    }
                    .buttonStyle(.plain)
                    .liquidGlassCapsule(interactive: true)
                    .accessibilityLabel(isFavorite ? "Remove from Favorites" : "Add to Favorites")
                }
            }

            if activeItem.progressFraction > 0.01 && !activeItem.isSeries {
                VStack(alignment: .leading, spacing: 6) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.14))
                            Capsule()
                                .fill(DuoTheme.accent)
                                .frame(width: geo.size.width * activeItem.progressFraction)
                        }
                    }
                    .frame(height: 5)

                    HStack {
                        Text("\(Int(round(activeItem.progressFraction * 100)))% watched")
                        Spacer()
                        if let rem = activeItem.remainingDurationText {
                            Text(rem)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }

            if let genres = activeItem.Genres, !genres.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(genres, id: \.self) { genre in
                            Text(genre)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(DuoTheme.surface, in: Capsule())
                        }
                    }
                }
            }

            if let overview = activeItem.Overview, !overview.isEmpty {
                Text(overview)
                    .font(.body)
                    .foregroundStyle(.primary.opacity(0.9))
                    .lineSpacing(3)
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
                                .background(DuoTheme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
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
                                DuoTheme.surfaceElevated
                                    .frame(width: 112, height: 64)
                                    .overlay {
                                        CachedAsyncImage(url: client.episodeThumbURL(for: ep, maxWidth: 320)) { img in
                                            img.resizable().scaledToFill()
                                        } placeholder: {
                                            Color.clear
                                        }
                                    }
                                    .clipped()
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
                            .background(DuoTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        } else if let sources = activeItem.MediaSources, !sources.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text(sources.count == 1 ? "Media File" : "Available Streams")
                    .font(.headline)

                ForEach(sources) { source in
                    Button {
                        playbackTarget = PlaybackTarget(item: activeItem, mediaSourceId: source.Id)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "film.stack")
                                .font(.title3)
                                .foregroundStyle(DuoTheme.accent)
                                .frame(width: 36, height: 36)
                                .background(DuoTheme.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

                            VStack(alignment: .leading, spacing: 3) {
                                Text(source.displayLabel)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                HStack(spacing: 6) {
                                    if let fileName = source.Name, !fileName.isEmpty {
                                        Text(fileName)
                                            .lineLimit(1)
                                    }
                                    if let container = source.Container {
                                        Text("• \(container.uppercased())")
                                    }
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }

                            Spacer(minLength: 8)

                            Image(systemName: "play.fill")
                                .font(.subheadline)
                                .foregroundStyle(DuoTheme.accent)
                        }
                        .padding(14)
                        .background(DuoTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(DuoTheme.border, lineWidth: 0.75)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func loadDetails() async {
        isFavorite = item.UserData?.IsFavorite ?? false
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
