import SwiftUI

struct SearchView: View {
    @Environment(JellyfinClient.self) private var client
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var query = ""
    @State private var results: [MediaItem] = []
    @State private var isSearching = false

    private var columns: [GridItem] {
        let minWidth: CGFloat = horizontalSizeClass == .regular ? 145 : 108
        return [GridItem(.adaptive(minimum: minWidth, maximum: 190), spacing: 14)]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ContentUnavailableView(
                        "Search Jellyfin",
                        systemImage: "magnifyingglass",
                        description: Text("Find movies, series, and episodes on your server.")
                    )
                    .padding(.top, 80)
                } else if isSearching && results.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 240)
                } else if results.isEmpty {
                    ContentUnavailableView.search(text: query)
                        .padding(.top, 80)
                } else {
                    LazyVGrid(columns: columns, spacing: 18) {
                        ForEach(results) { item in
                            NavigationLink(value: item) {
                                PosterCard(item: item)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding()
                }
            }
            .background(Color(red: 0.05, green: 0.05, blue: 0.08).ignoresSafeArea())
            .navigationTitle("Search")
            .searchable(text: $query, prompt: "Movies, shows, episodes...")
            .navigationDestination(for: MediaItem.self) { item in
                ItemDetailView(item: item)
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
