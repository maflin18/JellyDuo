import SwiftUI

struct SearchView: View {
    @Environment(JellyfinClient.self) private var client

    @State private var query = ""
    @State private var results: [MediaItem] = []
    @State private var isSearching = false
    @State private var playingItem: MediaItem?
    @State private var viewingPhoto: MediaItem?
    @State private var detailItem: MediaItem?
    @State private var safeWidth: CGFloat = 382

    var body: some View {
        NavigationStack {
            ScrollView {
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ContentUnavailableView(
                        "Search Videos & Folders",
                        systemImage: "magnifyingglass",
                        description: Text("Find months, years, home videos, and collections.")
                    )
                    .padding(.top, 80)
                } else if isSearching && results.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 240)
                } else if results.isEmpty {
                    ContentUnavailableView.search(text: query)
                        .padding(.top, 80)
                } else {
                    DuoAdaptiveGrid(items: results, safeWidth: safeWidth) { item in
                        MediaItemTile(
                            item: item,
                            showsTwoLineTitle: true,
                            onPlay: { playingItem = $0 },
                            onViewPhoto: { viewingPhoto = $0 },
                            onShowDetails: { detailItem = $0 }
                        )
                    }
                    .padding(.vertical, 14)
                }
            }
            .measureClearWidth($safeWidth)
            .scrollDismissesKeyboard(.interactively)
            .background(DuoTheme.background.ignoresSafeArea())
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "Months, videos, collections...")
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
            .task(id: query) {
                let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !q.isEmpty else {
                    results = []
                    return
                }
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                isSearching = true
                defer { isSearching = false }
                results = (try? await client.search(query: q)) ?? []
            }
        }
    }
}
