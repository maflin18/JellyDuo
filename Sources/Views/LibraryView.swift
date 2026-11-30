import SwiftUI

struct LibraryViewScreen: View {
    @Environment(JellyfinClient.self) private var client
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var favorites: [MediaItem] = []
    @State private var selectedLibraryId: String? = nil
    @State private var libraryItems: [MediaItem] = []
    @State private var isLoading = false

    private var columns: [GridItem] {
        let minWidth: CGFloat = horizontalSizeClass == .regular ? 145 : 108
        return [GridItem(.adaptive(minimum: minWidth, maximum: 190), spacing: 14)]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        LiquidGlassGroup(spacing: 8) {
                            HStack(spacing: 8) {
                                filterChip(title: "Favorites", isSelected: selectedLibraryId == nil) {
                                    selectedLibraryId = nil
                                }
                                ForEach(client.libraries) { lib in
                                    filterChip(title: lib.Name, isSelected: selectedLibraryId == lib.Id) {
                                        selectedLibraryId = lib.Id
                                    }
                                }
                            }
                        }
                        .padding(.horizontal)
                    }

                    let displayed = selectedLibraryId == nil ? favorites : libraryItems
                    if isLoading && displayed.isEmpty {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 240)
                    } else if displayed.isEmpty {
                        ContentUnavailableView(
                            selectedLibraryId == nil ? "No Favorites Yet" : "Empty Library",
                            systemImage: "heart.slash",
                            description: Text("Items you favorite on Jellyfin will appear here.")
                        )
                        .padding(.top, 40)
                    } else {
                        LazyVGrid(columns: columns, spacing: 18) {
                            ForEach(displayed) { item in
                                NavigationLink(value: item) {
                                    PosterCard(item: item)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal)
                    }
                }
                .padding(.vertical, 12)
            }
            .background(Color(red: 0.05, green: 0.05, blue: 0.08).ignoresSafeArea())
            .navigationTitle("Library")
            .navigationDestination(for: MediaItem.self) { item in
                ItemDetailView(item: item)
            }
            .task(id: selectedLibraryId ?? "favorites") {
                await loadSelection()
            }
        }
    }

    private func filterChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? .white : .secondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
        .liquidGlassCapsule(interactive: true)
    }

    private func loadSelection() async {
        isLoading = true
        defer { isLoading = false }
        if let libId = selectedLibraryId {
            libraryItems = (try? await client.fetchLibraryItems(parentId: libId)) ?? []
        } else {
            favorites = (try? await client.fetchFavorites()) ?? []
        }
    }
}
