import Foundation

struct AuthRequest: Encodable {
    let Username: String
    let Pw: String
}

struct AuthResponse: Decodable {
    let User: JellyfinUser
    let AccessToken: String
    let ServerId: String?
}

struct JellyfinUser: Decodable, Sendable {
    let Id: String
    let Name: String
}

struct ItemsResponse: Decodable, Sendable {
    let Items: [MediaItem]
    let TotalRecordCount: Int?
}

struct MediaItem: Decodable, Identifiable, Hashable, Sendable {
    let Id: String
    let Name: String
    let `Type`: String
    let Overview: String?
    let ProductionYear: Int?
    let CommunityRating: Double?
    let OfficialRating: String?
    let RunTimeTicks: Int64?
    let Genres: [String]?
    let SeriesName: String?
    let SeriesId: String?
    let SeasonName: String?
    let IndexNumber: Int?
    let ParentIndexNumber: Int?
    let ImageTags: [String: String]?
    let BackdropImageTags: [String]?
    let UserData: UserData?
    let People: [Person]?
    let MediaSources: [MediaSource]?

    var id: String { Id }

    var isSeries: Bool { `Type` == "Series" }
    var isEpisode: Bool { `Type` == "Episode" }
    var isMovie: Bool { `Type` == "Movie" }

    var runtimeMinutes: Int? {
        guard let ticks = RunTimeTicks, ticks > 0 else { return nil }
        return Int(ticks / 600_000_000)
    }

    var formattedRuntime: String? {
        guard let mins = runtimeMinutes else { return nil }
        let hours = mins / 60
        let rem = mins % 60
        if hours > 0 {
            return "\(hours)h \(rem)m"
        }
        return "\(mins)m"
    }

    var progressFraction: Double {
        guard let pos = UserData?.PlaybackPositionTicks,
              let total = RunTimeTicks,
              total > 0, pos > 0 else { return 0 }
        return min(max(Double(pos) / Double(total), 0), 1)
    }

    var episodeCode: String? {
        guard let s = ParentIndexNumber, let e = IndexNumber else { return nil }
        return String(format: "S%02dE%02d", s, e)
    }
}

struct UserData: Decodable, Hashable, Sendable {
    let PlaybackPositionTicks: Int64?
    let PlayedPercentage: Double?
    let Played: Bool?
    let IsFavorite: Bool?
}

struct Person: Decodable, Identifiable, Hashable, Sendable {
    let Id: String?
    let Name: String
    let Role: String?
    let `Type`: String?

    var id: String { Id ?? Name }
}

struct MediaSource: Decodable, Identifiable, Hashable, Sendable {
    let Id: String
    let Name: String?
    let Container: String?
    let Bitrate: Int?
    let MediaStreams: [MediaStream]?

    var id: String { Id }

    var displayLabel: String {
        let videoStream = MediaStreams?.first(where: { $0.`Type` == "Video" })
        let res = videoStream?.DisplayTitle ?? Container?.uppercased() ?? "Default"
        if let bitrate = Bitrate, bitrate > 0 {
            let mbps = Double(bitrate) / 1_000_000.0
            return String(format: "%@ (%.1f Mbps)", res, mbps)
        }
        return res
    }
}

struct MediaStream: Decodable, Hashable, Sendable {
    let `Type`: String?
    let Codec: String?
    let DisplayTitle: String?
    let Language: String?
    let Height: Int?
    let Width: Int?
}

struct LibraryView: Decodable, Identifiable, Hashable, Sendable {
    let Id: String
    let Name: String
    let CollectionType: String?

    var id: String { Id }
}

struct LibraryViewsResponse: Decodable, Sendable {
    let Items: [LibraryView]
}

struct PlaybackProgressPayload: Encodable {
    let ItemId: String
    let PositionTicks: Int64
    let IsPaused: Bool
    let PlayMethod: String
}

enum DiscoverMediaType: String, CaseIterable, Identifiable {
    case movie = "Movie"
    case series = "Series"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .movie: return "Movies"
        case .series: return "Series"
        }
    }
}

enum DiscoverSort: String, CaseIterable, Identifiable {
    case dateCreated = "DateCreated"
    case communityRating = "CommunityRating"
    case premiereDate = "PremiereDate"
    case sortName = "SortName"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .dateCreated: return "Recently Added"
        case .communityRating: return "Top Rated"
        case .premiereDate: return "Release Date"
        case .sortName: return "A–Z"
        }
    }

    var sortOrder: String {
        self == .sortName ? "Ascending" : "Descending"
    }
}

struct QuickConnectResult: Decodable, Sendable {
    let Secret: String
    let Code: String
    let Authenticated: Bool?
}

struct QuickConnectAuthRequest: Encodable {
    let Secret: String
}
