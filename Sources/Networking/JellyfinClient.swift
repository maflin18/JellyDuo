import Foundation
import Observation

@Observable
@MainActor
final class JellyfinClient {
    var serverURLString: String = ""
    var userId: String = ""
    var username: String = ""
    var accessToken: String = ""
    var isAuthenticated: Bool = false

    var libraries: [LibraryView] = []
    var homeSections: [ResolvedHomeSection] = []
    var usingPluginSections: Bool = false
    var isLoadingHome: Bool = false
    var lastError: String?

    private let deviceId: String
    private let session: URLSession

    init() {
        if let storedId = UserDefaults.standard.string(forKey: "jellyduo.deviceId") {
            self.deviceId = storedId
        } else {
            let newId = UUID().uuidString
            UserDefaults.standard.set(newId, forKey: "jellyduo.deviceId")
            self.deviceId = newId
        }

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.waitsForConnectivity = true
        self.session = URLSession(configuration: config)

        restoreSession()
    }

    private func restoreSession() {
        if let url = KeychainHelper.read(account: "serverURL"),
           let uid = KeychainHelper.read(account: "userId"),
           let token = KeychainHelper.read(account: "accessToken"),
           !url.isEmpty, !uid.isEmpty, !token.isEmpty {
            self.serverURLString = url
            self.userId = uid
            self.accessToken = token
            self.username = KeychainHelper.read(account: "username") ?? ""
            self.isAuthenticated = true
        }
    }

    func signOut() {
        KeychainHelper.delete(account: "serverURL")
        KeychainHelper.delete(account: "userId")
        KeychainHelper.delete(account: "accessToken")
        KeychainHelper.delete(account: "username")
        serverURLString = ""
        userId = ""
        username = ""
        accessToken = ""
        isAuthenticated = false
        libraries = []
        homeSections = []
        usingPluginSections = false
    }

    private func normalizedBaseURL(_ raw: String) -> String {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleaned.hasPrefix("http://") && !cleaned.hasPrefix("https://") {
            cleaned = "http://" + cleaned
        }
        while cleaned.hasSuffix("/") {
            cleaned.removeLast()
        }
        return cleaned
    }

    private func authHeader(includeToken: Bool = true) -> String {
        var header = "MediaBrowser Client=\"JellyDuo\", Device=\"iPhone Duo\", DeviceId=\"\(deviceId)\", Version=\"3.3.0\""
        if includeToken && !accessToken.isEmpty {
            header += ", Token=\"\(accessToken)\""
        }
        return header
    }

    private func makeRequest(path: String, queryItems: [URLQueryItem] = [], method: String = "GET", includeToken: Bool = true) throws -> URLRequest {
        guard var components = URLComponents(string: serverURLString + path) else {
            throw URLError(.badURL)
        }
        if !queryItems.isEmpty {
            components.queryItems = queryItems
        }
        guard let url = components.url else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        let headerValue = authHeader(includeToken: includeToken)
        request.setValue(headerValue, forHTTPHeaderField: "Authorization")
        request.setValue(headerValue, forHTTPHeaderField: "X-Emby-Authorization")
        request.setValue("JellyDuo/3.3 (iPhone Duo)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    // MARK: - Auth

    func authenticate(serverURL: String, username: String, password: String) async throws {
        let base = normalizedBaseURL(serverURL)
        self.serverURLString = base

        var request = try makeRequest(path: "/Users/AuthenticateByName", method: "POST", includeToken: false)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(AuthRequest(Username: username, Pw: password))

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw NSError(domain: "JellyDuo", code: -1, userInfo: [NSLocalizedDescriptionKey: "No HTTP response from server."])
        }
        guard (200...299).contains(http.statusCode) else {
            let bodySnippet = String(data: data.prefix(180), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let detail = bodySnippet.isEmpty ? "HTTP \(http.statusCode)" : "HTTP \(http.statusCode): \(bodySnippet)"
            throw NSError(domain: "JellyDuo", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Sign-in failed (\(detail))."])
        }

        let auth = try JSONDecoder().decode(AuthResponse.self, from: data)
        saveAuthSession(base: base, auth: auth)
    }

    private func saveAuthSession(base: String, auth: AuthResponse) {
        self.userId = auth.User.Id
        self.username = auth.User.Name
        self.accessToken = auth.AccessToken
        self.isAuthenticated = true

        KeychainHelper.save(base, account: "serverURL")
        KeychainHelper.save(auth.User.Id, account: "userId")
        KeychainHelper.save(auth.AccessToken, account: "accessToken")
        KeychainHelper.save(auth.User.Name, account: "username")
    }

    func initiateQuickConnect(serverURL: String) async throws -> QuickConnectResult {
        let base = normalizedBaseURL(serverURL)
        self.serverURLString = base
        let request = try makeRequest(path: "/QuickConnect/Initiate", method: "POST", includeToken: false)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw NSError(domain: "JellyDuo", code: code, userInfo: [NSLocalizedDescriptionKey: "Quick Connect unavailable (HTTP \(code))."])
        }
        return try JSONDecoder().decode(QuickConnectResult.self, from: data)
    }

    func checkQuickConnect(secret: String) async throws -> Bool {
        let request = try makeRequest(
            path: "/QuickConnect/Connect",
            queryItems: [URLQueryItem(name: "secret", value: secret)],
            method: "GET",
            includeToken: false
        )
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            return false
        }
        let status = try JSONDecoder().decode(QuickConnectResult.self, from: data)
        if status.Authenticated == true {
            var authReq = try makeRequest(path: "/Users/AuthenticateWithQuickConnect", method: "POST", includeToken: false)
            authReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
            authReq.httpBody = try JSONEncoder().encode(QuickConnectAuthRequest(Secret: secret))
            let (authData, authResp) = try await session.data(for: authReq)
            guard let authHttp = authResp as? HTTPURLResponse, (200...299).contains(authHttp.statusCode) else {
                return false
            }
            let auth = try JSONDecoder().decode(AuthResponse.self, from: authData)
            saveAuthSession(base: serverURLString, auth: auth)
            return true
        }
        return false
    }

    // MARK: - Home Screen Sections Plugin + Smart Folder Hierarchy Fallback

    func loadHome() async {
        guard isAuthenticated else { return }
        isLoadingHome = true
        lastError = nil
        defer { isLoadingHome = false }

        do {
            self.libraries = try await fetchLibraries()
        } catch {
            self.lastError = error.localizedDescription
            return
        }

        // 1. Try Jellyfin Home Screen Sections plugin first (`GET /HomeScreen/Sections`)
        if let pluginSections = await fetchPluginHomeSections(), !pluginSections.isEmpty {
            self.homeSections = pluginSections
            self.usingPluginSections = true
            return
        }

        // 2. Fallback: mirror the exact Year -> Month folder rows from Home Videos libraries
        self.usingPluginSections = false
        var fallbackSections: [ResolvedHomeSection] = []

        for lib in homeVideoLibraries {
            if let topFolders = try? await fetchFolderChildren(parentId: lib.Id, sort: .nameDesc) {
                let folders = topFolders.filter { $0.isFolderItem }
                if !folders.isEmpty {
                    for yearFolder in folders {
                        if let children = try? await fetchFolderChildren(parentId: yearFolder.Id, sort: .nameAsc), !children.isEmpty {
                            fallbackSections.append(
                                ResolvedHomeSection(
                                    id: yearFolder.Id,
                                    title: yearFolder.Name,
                                    sectionType: "FolderRow",
                                    route: nil,
                                    items: children
                                )
                            )
                        }
                    }
                } else if !topFolders.isEmpty {
                    fallbackSections.append(
                        ResolvedHomeSection(
                            id: lib.Id,
                            title: lib.Name,
                            sectionType: "LibraryRow",
                            route: nil,
                            items: topFolders
                        )
                    )
                }
            }
        }

        // If still empty, include all other libraries
        if fallbackSections.isEmpty {
            for lib in libraries {
                if let items = try? await fetchFolderChildren(parentId: lib.Id, sort: .dateDesc), !items.isEmpty {
                    fallbackSections.append(
                        ResolvedHomeSection(
                            id: lib.Id,
                            title: lib.Name,
                            sectionType: "LibraryRow",
                            route: nil,
                            items: items
                        )
                    )
                }
            }
        }

        self.homeSections = fallbackSections
    }

    var homeVideoLibraries: [LibraryView] {
        let matching = libraries.filter { lib in
            let ct = lib.CollectionType?.lowercased() ?? ""
            return ct == "homevideos" || ct == "photos" || ct.isEmpty || lib.Name.lowercased().contains("video")
        }
        return matching.isEmpty ? libraries : matching
    }

    private func fetchPluginHomeSections() async -> [ResolvedHomeSection]? {
        guard let request = try? makeRequest(
            path: "/HomeScreen/Sections",
            queryItems: [URLQueryItem(name: "UserId", value: userId)]
        ) else { return nil }

        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            return nil
        }

        var defs: [HomeSectionInfo] = []
        if let wrapped = try? JSONDecoder().decode(HomeSectionsResponse.self, from: data) {
            defs = wrapped.Items
        } else if let array = try? JSONDecoder().decode([HomeSectionInfo].self, from: data) {
            defs = array
        }

        guard !defs.isEmpty else { return nil }

        var resolved: [ResolvedHomeSection] = []
        for def in defs {
            if let items = await fetchPluginSectionItems(section: def), !items.isEmpty {
                resolved.append(
                    ResolvedHomeSection(
                        id: def.id,
                        title: def.title,
                        sectionType: def.Section,
                        route: def.Route,
                        items: items
                    )
                )
            }
        }
        return resolved.isEmpty ? nil : resolved
    }

    private func fetchPluginSectionItems(section: HomeSectionInfo) async -> [MediaItem]? {
        let encodedSection = section.Section.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? section.Section
        var query = [URLQueryItem(name: "UserId", value: userId)]
        if let additional = section.AdditionalData, !additional.isEmpty {
            query.append(URLQueryItem(name: "AdditionalData", value: additional))
        }
        guard let request = try? makeRequest(path: "/HomeScreen/Section/\(encodedSection)", queryItems: query),
              let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else {
            return nil
        }
        if let resp = try? JSONDecoder().decode(ItemsResponse.self, from: data) {
            return resp.Items
        }
        if let direct = try? JSONDecoder().decode([MediaItem].self, from: data) {
            return direct
        }
        return nil
    }

    // MARK: - Standard Jellyfin Endpoints

    func fetchLibraries() async throws -> [LibraryView] {
        let request = try makeRequest(path: "/Users/\(userId)/Views")
        let (data, _) = try await session.data(for: request)
        return try JSONDecoder().decode(LibraryViewsResponse.self, from: data).Items
    }

    func fetchFolderChildren(parentId: String, sort: FolderSortOrder = .nameAsc, limit: Int = 200) async throws -> [MediaItem] {
        let request = try makeRequest(
            path: "/Users/\(userId)/Items",
            queryItems: [
                URLQueryItem(name: "ParentId", value: parentId),
                URLQueryItem(name: "SortBy", value: sort.sortBy),
                URLQueryItem(name: "SortOrder", value: sort.sortOrder),
                URLQueryItem(name: "Limit", value: "\(limit)"),
                URLQueryItem(name: "Fields", value: "Overview,DateCreated,PremiereDate,ChildCount,PrimaryImageAspectRatio,MediaSources")
            ]
        )
        let (data, _) = try await session.data(for: request)
        return try JSONDecoder().decode(ItemsResponse.self, from: data).Items
    }

    func fetchFavorites() async throws -> [MediaItem] {
        let request = try makeRequest(
            path: "/Users/\(userId)/Items",
            queryItems: [
                URLQueryItem(name: "Filters", value: "IsFavorite"),
                URLQueryItem(name: "Recursive", value: "true"),
                URLQueryItem(name: "SortBy", value: "DateCreated"),
                URLQueryItem(name: "SortOrder", value: "Descending"),
                URLQueryItem(name: "Fields", value: "Overview,DateCreated,PremiereDate,ChildCount,MediaSources")
            ]
        )
        let (data, _) = try await session.data(for: request)
        return try JSONDecoder().decode(ItemsResponse.self, from: data).Items
    }

    func fetchCollections() async throws -> [MediaItem] {
        let request = try makeRequest(
            path: "/Users/\(userId)/Items",
            queryItems: [
                URLQueryItem(name: "IncludeItemTypes", value: "BoxSet"),
                URLQueryItem(name: "Recursive", value: "true"),
                URLQueryItem(name: "SortBy", value: "SortName"),
                URLQueryItem(name: "SortOrder", value: "Ascending"),
                URLQueryItem(name: "Fields", value: "Overview,DateCreated,ChildCount,PrimaryImageAspectRatio")
            ]
        )
        let (data, _) = try await session.data(for: request)
        return try JSONDecoder().decode(ItemsResponse.self, from: data).Items
    }

    func fetchItemDetails(itemId: String) async throws -> MediaItem {
        let request = try makeRequest(
            path: "/Users/\(userId)/Items/\(itemId)",
            queryItems: [
                URLQueryItem(name: "Fields", value: "Overview,Genres,People,MediaSources,DateCreated,PremiereDate,ChildCount")
            ]
        )
        let (data, _) = try await session.data(for: request)
        return try JSONDecoder().decode(MediaItem.self, from: data)
    }

    func fetchSeasons(seriesId: String) async throws -> [MediaItem] {
        let request = try makeRequest(
            path: "/Shows/\(seriesId)/Seasons",
            queryItems: [URLQueryItem(name: "UserId", value: userId)]
        )
        let (data, _) = try await session.data(for: request)
        return try JSONDecoder().decode(ItemsResponse.self, from: data).Items
    }

    func fetchEpisodes(seriesId: String, seasonId: String) async throws -> [MediaItem] {
        let request = try makeRequest(
            path: "/Shows/\(seriesId)/Episodes",
            queryItems: [
                URLQueryItem(name: "UserId", value: userId),
                URLQueryItem(name: "SeasonId", value: seasonId),
                URLQueryItem(name: "Fields", value: "Overview,MediaSources")
            ]
        )
        let (data, _) = try await session.data(for: request)
        return try JSONDecoder().decode(ItemsResponse.self, from: data).Items
    }

    func search(query: String) async throws -> [MediaItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let request = try makeRequest(
            path: "/Users/\(userId)/Items",
            queryItems: [
                URLQueryItem(name: "SearchTerm", value: trimmed),
                URLQueryItem(name: "Recursive", value: "true"),
                URLQueryItem(name: "Limit", value: "60"),
                URLQueryItem(name: "Fields", value: "Overview,DateCreated,PremiereDate,ChildCount,MediaSources")
            ]
        )
        let (data, _) = try await session.data(for: request)
        return try JSONDecoder().decode(ItemsResponse.self, from: data).Items
    }

    func toggleFavorite(itemId: String, currentlyFavorite: Bool) async throws {
        let method = currentlyFavorite ? "DELETE" : "POST"
        let request = try makeRequest(path: "/Users/\(userId)/FavoriteItems/\(itemId)", method: method)
        _ = try await session.data(for: request)
    }

    func reportProgress(itemId: String, positionSeconds: Double, isPaused: Bool, stopped: Bool = false) async {
        let ticks = Int64(max(0, positionSeconds) * 10_000_000)
        let path = stopped ? "/Sessions/Playing/Stopped" : "/Sessions/Playing/Progress"
        guard var request = try? makeRequest(path: path, method: "POST") else { return }
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload = PlaybackProgressPayload(
            ItemId: itemId,
            PositionTicks: ticks,
            IsPaused: isPaused,
            PlayMethod: "DirectStream"
        )
        request.httpBody = try? JSONEncoder().encode(payload)
        _ = try? await session.data(for: request)
    }

    // MARK: - Image & Stream URLs

    var userAvatarURL: URL? {
        guard !userId.isEmpty else { return nil }
        return URL(string: "\(serverURLString)/Users/\(userId)/Images/Primary?width=120&quality=90&api_key=\(accessToken)")
    }

    func primaryImageURL(for item: MediaItem, maxWidth: Int = 720) -> URL? {
        if item.isEpisode, !item.hasPrimaryImage, let sid = item.SeriesId {
            return URL(string: "\(serverURLString)/Items/\(sid)/Images/Primary?fillWidth=\(maxWidth)&quality=90&api_key=\(accessToken)")
        }
        return URL(string: "\(serverURLString)/Items/\(item.Id)/Images/Primary?fillWidth=\(maxWidth)&quality=90&api_key=\(accessToken)")
    }

    func landscapeImageURL(for item: MediaItem, maxWidth: Int = 800) -> URL? {
        if item.hasThumbImage {
            return URL(string: "\(serverURLString)/Items/\(item.Id)/Images/Thumb?fillWidth=\(maxWidth)&quality=90&api_key=\(accessToken)")
        }
        if item.hasPrimaryImage {
            return URL(string: "\(serverURLString)/Items/\(item.Id)/Images/Primary?fillWidth=\(maxWidth)&quality=90&api_key=\(accessToken)")
        }
        if item.BackdropImageTags?.isEmpty == false {
            return URL(string: "\(serverURLString)/Items/\(item.Id)/Images/Backdrop/0?maxWidth=\(maxWidth)&quality=90&api_key=\(accessToken)")
        }
        if let parentId = item.ParentBackdropItemId, item.ParentBackdropImageTags?.isEmpty == false {
            return URL(string: "\(serverURLString)/Items/\(parentId)/Images/Backdrop/0?maxWidth=\(maxWidth)&quality=90&api_key=\(accessToken)")
        }
        return URL(string: "\(serverURLString)/Items/\(item.Id)/Images/Primary?fillWidth=\(maxWidth)&quality=90&api_key=\(accessToken)")
    }

    func fullPhotoURL(for item: MediaItem) -> URL? {
        return URL(string: "\(serverURLString)/Items/\(item.Id)/Download?api_key=\(accessToken)")
    }

    func backdropImageURL(for item: MediaItem, maxWidth: Int = 1600) -> URL? {
        return landscapeImageURL(for: item, maxWidth: maxWidth)
    }

    func episodeThumbURL(for item: MediaItem, maxWidth: Int = 640) -> URL? {
        return landscapeImageURL(for: item, maxWidth: maxWidth)
    }

    var playbackHeaders: [String: String] {
        let auth = authHeader(includeToken: true)
        return [
            "Authorization": auth,
            "X-Emby-Authorization": auth,
            "User-Agent": "JellyDuo/3.3 (iPhone Duo)"
        ]
    }

    func directPlayURL(for item: MediaItem, mediaSourceId: String? = nil, container: String? = nil) -> URL? {
        let sourceId = mediaSourceId ?? item.MediaSources?.first?.Id ?? item.Id
        let rawExt = (container ?? item.MediaSources?.first?.Container ?? "mp4")
            .split(separator: ",")
            .first
            .map(String.init)?
            .lowercased() ?? "mp4"
        let ext = ["mp4", "mov", "m4v"].contains(rawExt) ? rawExt : "mp4"
        return URL(string: "\(serverURLString)/Videos/\(item.Id)/stream.\(ext)?static=true&MediaSourceId=\(sourceId)&DeviceId=\(deviceId)&api_key=\(accessToken)")
    }

    func requestPlaybackURLs(for item: MediaItem, mediaSourceId: String? = nil) async -> (primary: URL?, fallback: URL?) {
        let nativeContainers: Set<String> = ["mp4", "mov", "m4v"]
        let knownContainer = item.MediaSources?.first?.Container?.lowercased() ?? ""
        let directURL = directPlayURL(for: item, mediaSourceId: mediaSourceId, container: knownContainer)

        // Ask Jellyfin PlaybackInfo for server-approved DirectStream / HLS Transcoding URLs with a valid PlaySessionId
        var hlsFallback: URL? = nil
        if var req = try? makeRequest(
            path: "/Items/\(item.Id)/PlaybackInfo",
            queryItems: [
                URLQueryItem(name: "UserId", value: userId),
                URLQueryItem(name: "AutoOpenLiveStream", value: "true")
            ],
            method: "POST"
        ) {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            let profile: [String: Any] = [
                "UserId": userId,
                "MediaSourceId": mediaSourceId ?? item.MediaSources?.first?.Id ?? item.Id,
                "MaxStreamingBitrate": 80_000_000,
                "AutoOpenLiveStream": true,
                "DeviceProfile": [
                    "Name": "JellyDuo iOS",
                    "MaxStreamingBitrate": 80_000_000,
                    "DirectPlayProfiles": [
                        ["Container": "mp4,m4v,mov", "Type": "Video", "VideoCodec": "h264,hevc,h265", "AudioCodec": "aac,mp3,alac,flac,ac3,eac3"]
                    ],
                    "TranscodingProfiles": [
                        [
                            "Container": "mp4",
                            "Type": "Video",
                            "VideoCodec": "h264,hevc",
                            "AudioCodec": "aac",
                            "Protocol": "hls",
                            "EstimateContentLength": false,
                            "EnableMpegtsM2TsMode": false,
                            "TranscodeSeekInfo": "Auto",
                            "CopyTimestamps": false,
                            "Context": "Streaming",
                            "MaxAudioChannels": "6",
                            "MinSegments": 1,
                            "SegmentLength": 6
                        ]
                    ]
                ]
            ]
            req.httpBody = try? JSONSerialization.data(withJSONObject: profile)

            if let (data, resp) = try? await session.data(for: req),
               let http = resp as? HTTPURLResponse,
               (200...299).contains(http.statusCode),
               let info = try? JSONDecoder().decode(PlaybackInfoResponse.self, from: data) {
                let matchedSource = info.MediaSources?.first(where: { mediaSourceId == nil || $0.Id == mediaSourceId }) ?? info.MediaSources?.first
                let srcContainer = (matchedSource?.Container ?? "").lowercased()
                let isNative = srcContainer.split(separator: ",").contains { nativeContainers.contains(String($0)) }

                if let transcodePath = matchedSource?.TranscodingUrl, !transcodePath.isEmpty {
                    let full = transcodePath.hasPrefix("http") ? transcodePath : (serverURLString + transcodePath)
                    hlsFallback = URL(string: full)
                } else if let playSession = info.PlaySessionId {
                    let sid = matchedSource?.Id ?? mediaSourceId ?? item.Id
                    hlsFallback = URL(string: "\(serverURLString)/Videos/\(item.Id)/master.m3u8?MediaSourceId=\(sid)&DeviceId=\(deviceId)&PlaySessionId=\(playSession)&api_key=\(accessToken)&VideoCodec=h264,hevc&AudioCodec=aac&SegmentContainer=mp4")
                }

                if let directPath = matchedSource?.DirectStreamUrl, !directPath.isEmpty, isNative {
                    let full = directPath.hasPrefix("http") ? directPath : (serverURLString + directPath)
                    return (URL(string: full), hlsFallback)
                }
                if isNative {
                    return (directPlayURL(for: item, mediaSourceId: matchedSource?.Id ?? mediaSourceId, container: srcContainer), hlsFallback)
                }
                if let hls = hlsFallback {
                    return (hls, directURL)
                }
            }
        }

        // Fast fallback if PlaybackInfo didn't respond: direct play MP4/MOV first
        return (directURL, hlsFallback)
    }
}
