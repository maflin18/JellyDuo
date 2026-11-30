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
    let PrimaryImageTag: String?
}

struct ItemsResponse: Decodable, Sendable {
    let Items: [MediaItem]
    let TotalRecordCount: Int?
}

/// Models responses from the Jellyfin Home Screen Sections plugin (`GET /HomeScreen/Sections`).
struct HomeSectionsResponse: Decodable, Sendable {
    let Items: [HomeSectionInfo]
}

struct HomeSectionInfo: Decodable, Identifiable, Hashable, Sendable {
    let Section: String
    let DisplayText: String?
    let AdditionalData: String?
    let Limit: Int?
    let Route: String?
    let ViewMode: String?

    var id: String { "\(Section)::\(DisplayText ?? "")::\(AdditionalData ?? "")" }
    var title: String {
        if let text = DisplayText, !text.isEmpty { return text }
        return Section
    }
}

struct ResolvedHomeSection: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let sectionType: String
    let route: String?
    let items: [MediaItem]
}

struct MediaItem: Decodable, Identifiable, Hashable, Sendable {
    let Id: String
    let Name: String
    let `Type`: String
    let IsFolder: Bool?
    let Overview: String?
    let ProductionYear: Int?
    let PremiereDate: String?
    let DateCreated: String?
    let CommunityRating: Double?
    let OfficialRating: String?
    let RunTimeTicks: Int64?
    let Genres: [String]?
    let SeriesName: String?
    let SeriesId: String?
    let SeasonName: String?
    let IndexNumber: Int?
    let ParentIndexNumber: Int?
    let ChildCount: Int?
    let ImageTags: [String: String]?
    let BackdropImageTags: [String]?
    let ParentBackdropImageTags: [String]?
    let ParentBackdropItemId: String?
    let UserData: UserData?
    let People: [Person]?
    let MediaSources: [MediaSource]?

    var id: String { Id }

    var isFolderItem: Bool {
        if IsFolder == true { return true }
        return ["Folder", "CollectionFolder", "UserView", "BoxSet", "PhotoAlbum", "AggregateFolder"].contains(`Type`)
    }

    var isCollection: Bool { `Type` == "BoxSet" }
    var isPhoto: Bool { `Type` == "Photo" }
    var isSeries: Bool { `Type` == "Series" }
    var isEpisode: Bool { `Type` == "Episode" }
    var isMovie: Bool { `Type` == "Movie" }
    var isVideo: Bool { `Type` == "Video" || `Type` == "MusicVideo" }

    var hasPrimaryImage: Bool { ImageTags?["Primary"] != nil }
    var hasThumbImage: Bool { ImageTags?["Thumb"] != nil }
    var hasBackdropImage: Bool { (BackdropImageTags?.isEmpty == false) || (ParentBackdropImageTags?.isEmpty == false) }

    var runtimeSeconds: Int? {
        guard let ticks = RunTimeTicks, ticks > 0 else { return nil }
        return Int(ticks / 10_000_000)
    }

    var formattedDuration: String? {
        guard let totalSec = runtimeSeconds, totalSec > 0 else { return nil }
        let hours = totalSec / 3600
        let mins = (totalSec % 3600) / 60
        let secs = totalSec % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, mins, secs)
        }
        return String(format: "%d:%02d", mins, secs)
    }

    var formattedRuntime: String? {
        guard let totalSec = runtimeSeconds, totalSec > 0 else { return nil }
        let mins = totalSec / 60
        let hours = mins / 60
        let rem = mins % 60
        if hours > 0 { return "\(hours)h \(rem)m" }
        if mins > 0 { return "\(mins)m" }
        return "\(totalSec)s"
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

struct QuickConnectResult: Decodable, Sendable {
    let Secret: String
    let Code: String
    let Authenticated: Bool?
}

struct QuickConnectAuthRequest: Encodable {
    let Secret: String
}

enum FolderSortOrder: String, CaseIterable, Identifiable {
    case nameAsc = "SortName_Asc"
    case nameDesc = "SortName_Desc"
    case dateDesc = "DateCreated_Desc"
    case premiereDesc = "PremiereDate_Desc"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .nameAsc: return "Name (A–Z)"
        case .nameDesc: return "Name (Z–A)"
        case .dateDesc: return "Newest Added"
        case .premiereDesc: return "Date Recorded"
        }
    }

    var sortBy: String {
        switch self {
        case .nameAsc, .nameDesc: return "IsFolder,SortName"
        case .dateDesc: return "IsFolder,DateCreated"
        case .premiereDesc: return "IsFolder,PremiereDate,SortName"
        }
    }

    var sortOrder: String {
        self == .nameAsc ? "Ascending" : "Descending"
    }
}

struct PlaybackInfoResponse: Decodable, Sendable {
    let MediaSources: [PlaybackMediaSource]?
    let PlaySessionId: String?
}

struct PlaybackMediaSource: Decodable, Sendable {
    let Id: String?
    let Container: String?
    let SupportsDirectPlay: Bool?
    let SupportsDirectStream: Bool?
    let SupportsTranscoding: Bool?
    let DirectStreamUrl: String?
    let TranscodingUrl: String?
}
