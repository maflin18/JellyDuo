import SwiftUI

enum AppTab: Hashable {
    case board
    case discover
    case library
    case search
}

/// Standard SwiftUI TabView with `.sidebarAdaptable` so iPhone Duo automatically
/// places navigation on the vertical axis when unfolded and collapses cleanly on
/// the outer display—without overriding Apple's default bar placement.
struct MainTabView: View {
    @State private var selectedTab: AppTab = .board

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Board", systemImage: "square.grid.2x2.fill", value: AppTab.board) {
                BoardView()
            }

            Tab("Discover", systemImage: "safari.fill", value: AppTab.discover) {
                DiscoverView()
            }

            Tab("Library", systemImage: "books.vertical.fill", value: AppTab.library) {
                LibraryViewScreen()
            }

            Tab("Search", systemImage: "magnifyingglass", value: AppTab.search, role: .search) {
                SearchView()
            }
        }
        .tabViewStyle(.sidebarAdaptable)
    }
}
