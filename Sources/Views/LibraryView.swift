import SwiftUI

/// Recursive folder & collection grid browser (e.g. 2026 -> 05 - May 2026 -> Videos & Photos).
/// Tapping a video plays immediately; long-pressing offers Video Details and Favorites.
struct FolderBrowserView: View {
    @Environment(JellyfinClient.self) private var client
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let folder: MediaItem

    @State private var items: [MediaItem] = []
    @State private var sort: FolderSortOrder = .nameAsc
    @State private var isLoading = false
    @State private var playingItem: MediaItem?
    @State private var viewingPhoto: MediaItem?
    @State private var detailItem: MediaItem?

    private var columns: [GridItem] {
        let minWidth: CGFloat = horizontalSizeClass == .regular ? 220 : 158
        return [GridItem(.adaptive(minimum: minWidth, maximum: 320), spacing: 16)]
    }

    var body: some View {
        ScrollView {
            if isLoading && items.isEmpty {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 260)
            } else if items.isEmpty {
                ContentUnavailableView("Empty Folder", systemImage: "folder", description: Text("No items inside \(folder.Name)."))
                    .padding(.top, 60)
            } else {
                LazyVGrid(columns: columns, spacing: 20) {
                    ForEach(items) { item in
                        MediaItemTile(
                            item: item,
                            onPlay: { playingItem = $0 },
                            onViewPhoto: { viewingPhoto = $0 },
                            onShowDetails: { detailItem = $0 },
                            onFavoriteToggled: { Task { await loadItems() } }
                        )
                    }
                }
                .padding(.horizontal, horizontalSizeClass == .regular ? 24 : 16)
                .padding(.vertical, 14)
            }
        }
        .background(Color(red: 0.05, green: 0.05, blue: 0.06).ignoresSafeArea())
        .navigationTitle(folder.Name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    ForEach(FolderSortOrder.allCases) { option in
                        Button {
                            sort = option
                        } label: {
                            if option == sort {
                                Label(option.title, systemImage: "checkmark")
                            } else {
                                Text(option.title)
                            }
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                }
            }
        }
        .navigationDestination(item: $detailItem) { item in
            ItemDetailView(item: item)
        }
        .fullScreenCover(item: $playingItem) { item in
            PlayerView(item: item)
        }
        .fullScreenCover(item: $viewingPhoto) { photo in
            PhotoViewerView(item: photo)
        }
        .refreshable {
            await loadItems()
        }
        .task(id: sort.rawValue) {
            await loadItems()
        }
    }

    private func loadItems() async {
        isLoading = true
        defer { isLoading = false }
        items = (try? await client.fetchFolderChildren(parentId: folder.Id, sort: sort)) ?? []
    }
}

struct FavoritesTabView: View {
    @Environment(JellyfinClient.self) private var client
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var items: [MediaItem] = []
    @State private var isLoading = false
    @State private var playingItem: MediaItem?
    @State private var viewingPhoto: MediaItem?
    @State private var detailItem: MediaItem?

    private var columns: [GridItem] {
        let minWidth: CGFloat = horizontalSizeClass == .regular ? 220 : 158
        return [GridItem(.adaptive(minimum: minWidth, maximum: 320), spacing: 16)]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if isLoading && items.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 260)
                } else if items.isEmpty {
                    ContentUnavailableView("No Favorites Yet", systemImage: "heart", description: Text("Long-press any video or folder to add it to Favorites."))
                        .padding(.top, 80)
                } else {
                    LazyVGrid(columns: columns, spacing: 20) {
                        ForEach(items) { item in
                            MediaItemTile(
                                item: item,
                                onPlay: { playingItem = $0 },
                                onViewPhoto: { viewingPhoto = $0 },
                                onShowDetails: { detailItem = $0 },
                                onFavoriteToggled: { Task { await loadFavorites() } }
                            )
                        }
                    }
                    .padding(.horizontal, horizontalSizeClass == .regular ? 24 : 16)
                    .padding(.vertical, 14)
                }
            }
            .background(Color(red: 0.05, green: 0.05, blue: 0.06).ignoresSafeArea())
            .navigationTitle("Favorites")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { UserAvatarMenu() }
            }
            .navigationDestination(for: MediaItem.self) { item in
                if item.isFolderItem { FolderBrowserView(folder: item) } else { ItemDetailView(item: item) }
            }
            .navigationDestination(item: $detailItem) { item in
                ItemDetailView(item: item)
            }
            .fullScreenCover(item: $playingItem) { item in
                PlayerView(item: item)
            }
            .fullScreenCover(item: $viewingPhoto) { photo in
                PhotoViewerView(item: photo)
            }
            .refreshable { await loadFavorites() }
            .task { await loadFavorites() }
        }
    }

    private func loadFavorites() async {
        isLoading = true
        defer { isLoading = false }
        items = (try? await client.fetchFavorites()) ?? []
    }
}

struct HomeVideosTabView: View {
    @Environment(JellyfinClient.self) private var client
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var selectedLibraryId: String?
    @State private var items: [MediaItem] = []
    @State private var sort: FolderSortOrder = .nameDesc
    @State private var isLoading = false
    @State private var playingItem: MediaItem?
    @State private var viewingPhoto: MediaItem?
    @State private var detailItem: MediaItem?

    private var columns: [GridItem] {
        let minWidth: CGFloat = horizontalSizeClass == .regular ? 220 : 158
        return [GridItem(.adaptive(minimum: minWidth, maximum: 320), spacing: 16)]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if client.libraries.count > 1 {
                        ScrollView(.horizontal, showsIndicators: false) {
                            LiquidGlassGroup(spacing: 8) {
                                HStack(spacing: 8) {
                                    ForEach(client.libraries) { lib in
                                        let active = (selectedLibraryId ?? client.homeVideoLibraries.first?.Id) == lib.Id
                                        Button {
                                            selectedLibraryId = lib.Id
                                        } label: {
                                            Text(lib.Name)
                                                .font(.subheadline.weight(active ? .semibold : .regular))
                                                .foregroundStyle(active ? .white : .secondary)
                                                .padding(.horizontal, 14)
                                                .padding(.vertical, 8)
                                        }
                                        .buttonStyle(.plain)
                                        .liquidGlassCapsule(interactive: true)
                                    }
                                }
                            }
                            .padding(.horizontal, horizontalSizeClass == .regular ? 24 : 16)
                        }
                    }

                    if isLoading && items.isEmpty {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 260)
                    } else if items.isEmpty {
                        ContentUnavailableView("No Videos Found", systemImage: "photo.on.rectangle.angled")
                            .padding(.top, 80)
                    } else {
                        LazyVGrid(columns: columns, spacing: 20) {
                            ForEach(items) { item in
                                MediaItemTile(
                                    item: item,
                                    onPlay: { playingItem = $0 },
                                    onViewPhoto: { viewingPhoto = $0 },
                                    onShowDetails: { detailItem = $0 },
                                    onFavoriteToggled: { Task { await loadCurrentLibrary() } }
                                )
                            }
                        }
                        .padding(.horizontal, horizontalSizeClass == .regular ? 24 : 16)
                    }
                }
                .padding(.vertical, 14)
            }
            .background(Color(red: 0.05, green: 0.05, blue: 0.06).ignoresSafeArea())
            .navigationTitle("Home Videos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        ForEach(FolderSortOrder.allCases) { option in
                            Button { sort = option } label: {
                                if option == sort { Label(option.title, systemImage: "checkmark") } else { Text(option.title) }
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) { UserAvatarMenu() }
            }
            .navigationDestination(for: MediaItem.self) { item in
                if item.isFolderItem { FolderBrowserView(folder: item) } else { ItemDetailView(item: item) }
            }
            .navigationDestination(item: $detailItem) { item in
                ItemDetailView(item: item)
            }
            .fullScreenCover(item: $playingItem) { item in
                PlayerView(item: item)
            }
            .fullScreenCover(item: $viewingPhoto) { photo in
                PhotoViewerView(item: photo)
            }
            .refreshable { await loadCurrentLibrary() }
            .task(id: "\(selectedLibraryId ?? "")-\(sort.rawValue)") {
                await loadCurrentLibrary()
            }
        }
    }

    private func loadCurrentLibrary() async {
        if client.libraries.isEmpty {
            await client.loadHome()
        }
        guard let targetId = selectedLibraryId ?? client.homeVideoLibraries.first?.Id else { return }
        if selectedLibraryId == nil { selectedLibraryId = targetId }
        isLoading = true
        defer { isLoading = false }
        items = (try? await client.fetchFolderChildren(parentId: targetId, sort: sort)) ?? []
    }
}

struct CollectionsTabView: View {
    @Environment(JellyfinClient.self) private var client
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var collections: [MediaItem] = []
    @State private var isLoading = false
    @State private var playingItem: MediaItem?
    @State private var viewingPhoto: MediaItem?
    @State private var detailItem: MediaItem?

    private var columns: [GridItem] {
        let minWidth: CGFloat = horizontalSizeClass == .regular ? 220 : 158
        return [GridItem(.adaptive(minimum: minWidth, maximum: 320), spacing: 16)]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if isLoading && collections.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 260)
                } else if collections.isEmpty {
                    ContentUnavailableView("No Collections", systemImage: "rectangle.stack", description: Text("Collections created on Jellyfin will show up here."))
                        .padding(.top, 80)
                } else {
                    LazyVGrid(columns: columns, spacing: 20) {
                        ForEach(collections) { item in
                            MediaItemTile(
                                item: item,
                                onPlay: { playingItem = $0 },
                                onViewPhoto: { viewingPhoto = $0 },
                                onShowDetails: { detailItem = $0 },
                                onFavoriteToggled: { Task { await loadCollections() } }
                            )
                        }
                    }
                    .padding(.horizontal, horizontalSizeClass == .regular ? 24 : 16)
                    .padding(.vertical, 14)
                }
            }
            .background(Color(red: 0.05, green: 0.05, blue: 0.06).ignoresSafeArea())
            .navigationTitle("Collections")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { UserAvatarMenu() }
            }
            .navigationDestination(for: MediaItem.self) { item in
                if item.isFolderItem { FolderBrowserView(folder: item) } else { ItemDetailView(item: item) }
            }
            .navigationDestination(item: $detailItem) { item in
                ItemDetailView(item: item)
            }
            .fullScreenCover(item: $playingItem) { item in
                PlayerView(item: item)
            }
            .fullScreenCover(item: $viewingPhoto) { photo in
                PhotoViewerView(item: photo)
            }
            .refreshable { await loadCollections() }
            .task { await loadCollections() }
        }
    }

    private func loadCollections() async {
        isLoading = true
        defer { isLoading = false }
        collections = (try? await client.fetchCollections()) ?? []
    }
}

struct PhotoViewerView: View {
    @Environment(JellyfinClient.self) private var client
    @Environment(\.dismiss) private var dismiss

    let item: MediaItem
    @State private var scale: CGFloat = 1.0

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.ignoresSafeArea()

            AsyncImage(url: client.fullPhotoURL(for: item) ?? client.primaryImageURL(for: item, maxWidth: 2000)) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFit()
                        .scaleEffect(scale)
                        .gesture(
                            MagnifyGesture()
                                .onChanged { value in
                                    scale = max(1.0, min(value.magnification, 5.0))
                                }
                                .onEnded { _ in
                                    if scale < 1.1 { withAnimation { scale = 1.0 } }
                                }
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .failure:
                    ContentUnavailableView("Couldn't Load Photo", systemImage: "photo")
                default:
                    ProgressView()
                }
            }

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.headline)
                    .padding(12)
            }
            .buttonStyle(.plain)
            .liquidGlassCapsule(interactive: true)
            .padding()
        }
        .statusBarHidden(true)
    }
}
