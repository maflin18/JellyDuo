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
    var resumeItems: [MediaItem] = []
    var latestByLibrary: [String: [MediaItem]] = [:]
    var featuredItems: [MediaItem] = []
    var isLoadingBoard: Bool = false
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
        resumeItems = []
        latestByLibrary = [:]
        featuredItems = []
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
        var header = "MediaBrowser Client=\"JellyDuo\", Device=\"iPhone Duo\", DeviceId=\"\(deviceId)\", Version=\"2.0.0\""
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
        request.setValue("JellyDuo/2.0 (iPhone Duo)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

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
            throw NSError(domain: "JellyDuo", code: code, userInfo: [NSLocalizedDescriptionKey: "Quick Connect unavailable (HTTP \(code)). Make sure Quick Connect is enabled in Jellyfin Dashboard -> General."])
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

    func loadBoard() async {
        guard isAuthenticated else { return }
        isLoadingBoard = true
        lastError = nil
        defer { isLoadingBoard = false }

        do {
            async let libsTask = fetchLibraries()
            async let resumeTask = fetchResumeItems()
            let (libs, resume) = try await (libsTask, resumeTask)

            // Include movies, tvshows, homevideos, mixed, boxsets, and custom folders (exclude audio/books only)
            let excludedTypes: Set<String> = ["music", "books", "playlists"]
            self.libraries = libs.filter { lib in
                guard let ct = lib.CollectionType?.lowercased() else { return true }
                return !excludedTypes.contains(ct)
            }
            self.resumeItems = resume

            var latestMap: [String: [MediaItem]] = [:]
            var heroCandidates: [MediaItem] = []

            for lib in self.libraries.prefix(8) {
                if let items = try? await fetchLatestItems(parentId: lib.Id, limit: 20), !items.isEmpty {
                    latestMap[lib.Id] = items
                    heroCandidates.append(contentsOf: items.prefix(3))
                } else if let fallback = try? await fetchLibraryItems(parentId: lib.Id, limit: 20), !fallback.isEmpty {
                    latestMap[lib.Id] = fallback
                    heroCandidates.append(contentsOf: fallback.prefix(3))
                }
            }
            self.latestByLibrary = latestMap

            // Build Nuvio-style hero carousel: prioritize items with artwork, falling back to resume/latest
            let combined = resume + heroCandidates
            var seen = Set<String>()
            let unique = combined.filter { seen.insert($0.Id).inserted }
            let withArt = unique.filter { $0.hasBackdropImage || $0.hasPrimaryImage || $0.hasThumbImage }
            self.featuredItems = Array((withArt.isEmpty ? unique : withArt).prefix(5))
        } catch {
            self.lastError = error.localizedDescription
        }
    }

    func fetchLibraries() async throws -> [LibraryView] {
        let request = try makeRequest(path: "/Users/\(userId)/Views")
        let (data, _) = try await session.data(for: request)
        return try JSONDecoder().decode(LibraryViewsResponse.self, from: data).Items
    }

    func fetchResumeItems(limit: Int = 12) async throws -> [MediaItem] {
        let request = try makeRequest(
            path: "/Users/\(userId)/Items/Resume",
            queryItems: [
                URLQueryItem(name: "Limit", value: "\(limit)"),
                URLQueryItem(name: "Recursive", value: "true"),
                URLQueryItem(name: "Fields", value: "Overview,Genres,PrimaryImageAspectRatio,MediaSources"),
                URLQueryItem(name: "MediaTypes", value: "Video")
            ]
        )
        let (data, _) = try await session.data(for: request)
        return try JSONDecoder().decode(ItemsResponse.self, from: data).Items
    }

    func fetchLatestItems(parentId: String, limit: Int = 20) async throws -> [MediaItem] {
        let request = try makeRequest(
            path: "/Users/\(userId)/Items/Latest",
            queryItems: [
                URLQueryItem(name: "ParentId", value: parentId),
                URLQueryItem(name: "Limit", value: "\(limit)"),
                URLQueryItem(name: "Fields", value: "Overview,Genres,PrimaryImageAspectRatio,MediaSources")
            ]
        )
        let (data, _) = try await session.data(for: request)
        return try JSONDecoder().decode([MediaItem].self, from: data)
    }

    func fetchCatalog(mediaType: DiscoverMediaType, sort: DiscoverSort, limit: Int = 80) async throws -> [MediaItem] {
        let request = try makeRequest(
            path: "/Users/\(userId)/Items",
            queryItems: [
                URLQueryItem(name: "IncludeItemTypes", value: mediaType.rawValue),
                URLQueryItem(name: "Recursive", value: "true"),
                URLQueryItem(name: "SortBy", value: sort.rawValue),
                URLQueryItem(name: "SortOrder", value: sort.sortOrder),
                URLQueryItem(name: "Limit", value: "\(limit)"),
                URLQueryItem(name: "Fields", value: "Overview,Genres,PrimaryImageAspectRatio,MediaSources")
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
                URLQueryItem(name: "IncludeItemTypes", value: "Movie,Series,Episode,Video"),
                URLQueryItem(name: "Fields", value: "Overview,Genres,PrimaryImageAspectRatio,MediaSources")
            ]
        )
        let (data, _) = try await session.data(for: request)
        return try JSONDecoder().decode(ItemsResponse.self, from: data).Items
    }

    func fetchLibraryItems(parentId: String, limit: Int = 100) async throws -> [MediaItem] {
        let request = try makeRequest(
            path: "/Users/\(userId)/Items",
            queryItems: [
                URLQueryItem(name: "ParentId", value: parentId),
                URLQueryItem(name: "Recursive", value: "true"),
                URLQueryItem(name: "IncludeItemTypes", value: "Movie,Series,Video"),
                URLQueryItem(name: "SortBy", value: "DateCreated,SortName"),
                URLQueryItem(name: "SortOrder", value: "Descending"),
                URLQueryItem(name: "Limit", value: "\(limit)"),
                URLQueryItem(name: "Fields", value: "Overview,Genres,PrimaryImageAspectRatio,MediaSources")
            ]
        )
        let (data, _) = try await session.data(for: request)
        return try JSONDecoder().decode(ItemsResponse.self, from: data).Items
    }

    func fetchItemDetails(itemId: String) async throws -> MediaItem {
        let request = try makeRequest(
            path: "/Users/\(userId)/Items/\(itemId)",
            queryItems: [
                URLQueryItem(name: "Fields", value: "Overview,Genres,People,MediaSources,PrimaryImageAspectRatio")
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
                URLQueryItem(name: "IncludeItemTypes", value: "Movie,Series,Episode,Video"),
                URLQueryItem(name: "Limit", value: "40"),
                URLQueryItem(name: "Fields", value: "Overview,Genres,MediaSources")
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

    // MARK: - Smart Image URLs (never 404 when Backdrop is missing)

    func primaryImageURL(for item: MediaItem, maxWidth: Int = 520) -> URL? {
        if item.isEpisode, !item.hasPrimaryImage, let sid = item.SeriesId {
            return URL(string: "\(serverURLString)/Items/\(sid)/Images/Primary?fillWidth=\(maxWidth)&quality=90&api_key=\(accessToken)")
        }
        return URL(string: "\(serverURLString)/Items/\(item.Id)/Images/Primary?fillWidth=\(maxWidth)&quality=90&api_key=\(accessToken)")
    }

    func landscapeImageURL(for item: MediaItem, maxWidth: Int = 900) -> URL? {
        if item.hasThumbImage {
            return URL(string: "\(serverURLString)/Items/\(item.Id)/Images/Thumb?fillWidth=\(maxWidth)&quality=88&api_key=\(accessToken)")
        }
        if item.BackdropImageTags?.isEmpty == false {
            return URL(string: "\(serverURLString)/Items/\(item.Id)/Images/Backdrop/0?maxWidth=\(maxWidth)&quality=88&api_key=\(accessToken)")
        }
        if let parentId = item.ParentBackdropItemId, item.ParentBackdropImageTags?.isEmpty == false {
            return URL(string: "\(serverURLString)/Items/\(parentId)/Images/Backdrop/0?maxWidth=\(maxWidth)&quality=88&api_key=\(accessToken)")
        }
        return URL(string: "\(serverURLString)/Items/\(item.Id)/Images/Primary?fillWidth=\(maxWidth)&quality=90&api_key=\(accessToken)")
    }

    func backdropImageURL(for item: MediaItem, maxWidth: Int = 1600) -> URL? {
        if item.BackdropImageTags?.isEmpty == false {
            return URL(string: "\(serverURLString)/Items/\(item.Id)/Images/Backdrop/0?maxWidth=\(maxWidth)&quality=88&api_key=\(accessToken)")
        }
        if let parentId = item.ParentBackdropItemId, item.ParentBackdropImageTags?.isEmpty == false {
            return URL(string: "\(serverURLString)/Items/\(parentId)/Images/Backdrop/0?maxWidth=\(maxWidth)&quality=88&api_key=\(accessToken)")
        }
        if let sid = item.SeriesId {
            return URL(string: "\(serverURLString)/Items/\(sid)/Images/Backdrop/0?maxWidth=\(maxWidth)&quality=88&api_key=\(accessToken)")
        }
        if item.hasPrimaryImage {
            return URL(string: "\(serverURLString)/Items/\(item.Id)/Images/Primary?maxWidth=\(maxWidth)&quality=88&api_key=\(accessToken)")
        }
        return nil
    }

    func episodeThumbURL(for item: MediaItem, maxWidth: Int = 640) -> URL? {
        return landscapeImageURL(for: item, maxWidth: maxWidth)
    }

    func streamURL(for item: MediaItem, mediaSourceId: String? = nil, preferHLS: Bool = true) -> URL? {
        let sourceId = mediaSourceId ?? item.MediaSources?.first?.Id ?? item.Id
        if preferHLS {
            return URL(string: "\(serverURLString)/Videos/\(item.Id)/master.m3u8?MediaSourceId=\(sourceId)&DeviceId=\(deviceId)&api_key=\(accessToken)&VideoCodec=hevc,h264&AudioCodec=aac,ac3,eac3&MaxStreamingBitrate=40000000&TranscodingMaxAudioChannels=6&SegmentContainer=mp4")
        } else {
            return URL(string: "\(serverURLString)/Videos/\(item.Id)/stream?static=true&MediaSourceId=\(sourceId)&DeviceId=\(deviceId)&api_key=\(accessToken)")
        }
    }
}
