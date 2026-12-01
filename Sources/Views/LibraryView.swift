import SwiftUI

/// Recursive folder & collection grid browser (e.g. 2026 -> 05 - May 2026 -> Videos & Photos).
/// Tapping a video plays immediately; long-pressing offers Video Details and Favorites.
struct FolderBrowserView: View {
    @Environment(JellyfinClient.self) private var client

    let folder: MediaItem

    @State private var items: [MediaItem] = []
    @State private var sort: FolderSortOrder = .nameAsc
    @State private var isLoading = false
    @State private var playingItem: MediaItem?
    @State private var viewingPhoto: MediaItem?
    @State private var detailItem: MediaItem?
    @State private var safeWidth: CGFloat = 382

    var body: some View {
        ScrollView {
            if isLoading && items.isEmpty {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 260)
            } else if items.isEmpty {
                ContentUnavailableView("Empty Folder", systemImage: "folder", description: Text("No items inside \(folder.Name)."))
                    .padding(.top, 60)
            } else {
                DuoAdaptiveGrid(items: items, safeWidth: safeWidth) { item in
                    MediaItemTile(
                        item: item,
                        showsTwoLineTitle: true,
                        onPlay: { playingItem = $0 },
                        onViewPhoto: { viewingPhoto = $0 },
                        onShowDetails: { detailItem = $0 },
                        onFavoriteToggled: { Task { await loadItems() } }
                    )
                }
                .padding(.vertical, 14)
            }
        }
        .measureClearWidth($safeWidth)
        .background(DuoTheme.background.ignoresSafeArea())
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
                    Label("Sort", systemImage: "arrow.up.arrow.down")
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

    @State private var items: [MediaItem] = []
    @State private var isLoading = false
    @State private var playingItem: MediaItem?
    @State private var viewingPhoto: MediaItem?
    @State private var detailItem: MediaItem?
    @State private var safeWidth: CGFloat = 382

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
                    DuoAdaptiveGrid(items: items, safeWidth: safeWidth) { item in
                        MediaItemTile(
                            item: item,
                            showsTwoLineTitle: true,
                            onPlay: { playingItem = $0 },
                            onViewPhoto: { viewingPhoto = $0 },
                            onShowDetails: { detailItem = $0 },
                            onFavoriteToggled: { Task { await loadFavorites() } }
                        )
                    }
                    .padding(.vertical, 14)
                }
            }
            .measureClearWidth($safeWidth)
            .background(DuoTheme.background.ignoresSafeArea())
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

    @State private var selectedLibraryId: String?
    @State private var items: [MediaItem] = []
    @State private var sort: FolderSortOrder = .nameDesc
    @State private var isLoading = false
    @State private var playingItem: MediaItem?
    @State private var viewingPhoto: MediaItem?
    @State private var detailItem: MediaItem?
    @State private var safeWidth: CGFloat = 382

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
                                            withAnimation(.snappy(duration: 0.2)) {
                                                selectedLibraryId = lib.Id
                                            }
                                        } label: {
                                            Text(lib.Name)
                                                .font(.subheadline.weight(active ? .semibold : .regular))
                                                .foregroundStyle(active ? .white : .secondary)
                                                .padding(.horizontal, 14)
                                                .padding(.vertical, 8)
                                        }
                                        .buttonStyle(.plain)
                                        .modifier(LibraryChipStyle(isActive: active))
                                    }
                                }
                            }
                        }
                        .contentMargins(.horizontal, DuoMetrics.horizontalPadding(for: safeWidth), for: .scrollContent)
                        .mask(
                            LinearGradient(
                                stops: [
                                    .init(color: .black, location: 0.0),
                                    .init(color: .black, location: 0.90),
                                    .init(color: safeWidth < 540 ? .clear : .black, location: 1.0)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                    }

                    if isLoading && items.isEmpty {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 260)
                    } else if items.isEmpty {
                        ContentUnavailableView("No Videos Found", systemImage: "photo.on.rectangle.angled")
                            .padding(.top, 80)
                    } else {
                        DuoAdaptiveGrid(items: items, safeWidth: safeWidth) { item in
                            MediaItemTile(
                                item: item,
                                showsTwoLineTitle: true,
                                onPlay: { playingItem = $0 },
                                onViewPhoto: { viewingPhoto = $0 },
                                onShowDetails: { detailItem = $0 },
                                onFavoriteToggled: { Task { await loadCurrentLibrary() } }
                            )
                        }
                    }
                }
                .padding(.vertical, 14)
            }
            .measureClearWidth($safeWidth)
            .background(DuoTheme.background.ignoresSafeArea())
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
                        Label("Sort", systemImage: "arrow.up.arrow.down")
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

private struct LibraryChipStyle: ViewModifier {
    let isActive: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isActive {
            content.liquidGlassTintedCapsule(DuoTheme.accent.opacity(0.65), interactive: true)
        } else {
            content.liquidGlassCapsule(interactive: true)
        }
    }
}

struct CollectionsTabView: View {
    @Environment(JellyfinClient.self) private var client

    @State private var collections: [MediaItem] = []
    @State private var isLoading = false
    @State private var playingItem: MediaItem?
    @State private var viewingPhoto: MediaItem?
    @State private var detailItem: MediaItem?
    @State private var safeWidth: CGFloat = 382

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
                    DuoAdaptiveGrid(items: collections, safeWidth: safeWidth) { item in
                        MediaItemTile(
                            item: item,
                            showsTwoLineTitle: true,
                            onPlay: { playingItem = $0 },
                            onViewPhoto: { viewingPhoto = $0 },
                            onShowDetails: { detailItem = $0 },
                            onFavoriteToggled: { Task { await loadCollections() } }
                        )
                    }
                    .padding(.vertical, 14)
                }
            }
            .measureClearWidth($safeWidth)
            .background(DuoTheme.background.ignoresSafeArea())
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
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var dragDismissY: CGFloat = 0
    @State private var showChrome = true
    @State private var isFavorite: Bool = false

    var body: some View {
        ZStack {
            Color.black
                .opacity(max(0.35, 1.0 - abs(dragDismissY) / 340.0))
                .ignoresSafeArea()

            CachedAsyncImage(url: client.fullPhotoURL(for: item) ?? client.primaryImageURL(for: item, maxWidth: 2000)) { image in
                image
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .offset(x: offset.width, y: offset.height + dragDismissY)
                    .gesture(
                        MagnifyGesture()
                            .onChanged { value in
                                scale = max(1.0, min(lastScale * value.magnification, 5.0))
                            }
                            .onEnded { _ in
                                if scale < 1.08 {
                                    withAnimation(.spring(duration: 0.25)) {
                                        scale = 1.0
                                        offset = .zero
                                    }
                                    lastScale = 1.0
                                    lastOffset = .zero
                                } else {
                                    lastScale = scale
                                }
                            }
                    )
                    .simultaneousGesture(
                        DragGesture()
                            .onChanged { value in
                                if scale > 1.05 {
                                    offset = CGSize(
                                        width: lastOffset.width + value.translation.width,
                                        height: lastOffset.height + value.translation.height
                                    )
                                } else {
                                    dragDismissY = value.translation.height
                                }
                            }
                            .onEnded { value in
                                if scale > 1.05 {
                                    lastOffset = offset
                                } else if abs(value.translation.height) > 110 {
                                    dismiss()
                                } else {
                                    withAnimation(.spring(duration: 0.25)) {
                                        dragDismissY = 0
                                    }
                                }
                            }
                    )
                    .onTapGesture(count: 2) {
                        withAnimation(.spring(duration: 0.28)) {
                            if scale > 1.2 {
                                scale = 1.0
                                lastScale = 1.0
                                offset = .zero
                                lastOffset = .zero
                            } else {
                                scale = 2.5
                                lastScale = 2.5
                            }
                        }
                    }
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showChrome.toggle()
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } placeholder: {
                ProgressView()
                    .tint(.white)
            }

            if showChrome {
                VStack {
                    HStack(alignment: .center, spacing: 12) {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.headline)
                                .frame(width: 40, height: 40)
                        }
                        .buttonStyle(.plain)
                        .liquidGlassCapsule(interactive: true)
                        .accessibilityLabel("Close Photo")

                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.Name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            if let date = item.formattedRecordedDate {
                                Text(date)
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.75))
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.black.opacity(0.42), in: Capsule())

                        Spacer(minLength: 0)

                        Button {
                            Task {
                                try? await client.toggleFavorite(itemId: item.Id, currentlyFavorite: isFavorite)
                                isFavorite.toggle()
                            }
                        } label: {
                            Image(systemName: isFavorite ? "heart.fill" : "heart")
                                .font(.headline)
                                .foregroundStyle(isFavorite ? .pink : .white)
                                .frame(width: 40, height: 40)
                        }
                        .buttonStyle(.plain)
                        .liquidGlassCapsule(interactive: true)
                        .accessibilityLabel(isFavorite ? "Remove from Favorites" : "Add to Favorites")
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)

                    Spacer()
                }
                .transition(.opacity)
            }
        }
        .duoDisableVerticalToolbar()
        .statusBarHidden(!showChrome)
        .onAppear {
            isFavorite = item.UserData?.IsFavorite == true
        }
    }
}
