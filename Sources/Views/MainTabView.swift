import SwiftUI

enum AppTab: Hashable {
    case home
    case favorites
    case homeVideos
    case collections
    case search
}

/// Mirrors the custom Jellyfin web navigation (Home, Favorites, Home Videos, Collections, Search)
/// using native SwiftUI `TabView(.sidebarAdaptable)` so iPhone Duo automatically adapts it into
/// the vertical Liquid Glass navigation bar when unfolded.
struct MainTabView: View {
    @State private var selectedTab: AppTab = .home

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Home", systemImage: "house.fill", value: AppTab.home) {
                BoardView()
            }

            Tab("Favorites", systemImage: "heart.fill", value: AppTab.favorites) {
                FavoritesTabView()
            }

            Tab("Home Videos", systemImage: "photo.on.rectangle.angled", value: AppTab.homeVideos) {
                HomeVideosTabView()
            }

            Tab("Collections", systemImage: "rectangle.stack.fill", value: AppTab.collections) {
                CollectionsTabView()
            }

            Tab("Search", systemImage: "magnifyingglass", value: AppTab.search, role: .search) {
                SearchView()
            }
        }
        .tabViewStyle(.sidebarAdaptable)
    }
}
