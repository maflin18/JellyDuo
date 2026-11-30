import SwiftUI

struct DiscoverView: View {
    @Environment(JellyfinClient.self) private var client
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var mediaType: DiscoverMediaType = .all
    @State private var sort: DiscoverSort = .dateCreated
    @State private var items: [MediaItem] = []
    @State private var isLoading = false

    private var columns: [GridItem] {
        let minWidth: CGFloat = horizontalSizeClass == .regular ? 154 : 108
        return [GridItem(.adaptive(minimum: minWidth, maximum: 200), spacing: 16)]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 12) {
                        Picker("Type", selection: $mediaType) {
                            ForEach(DiscoverMediaType.allCases) { type in
                                Text(type.title).tag(type)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: horizontalSizeClass == .regular ? 340 : .infinity)

                        if horizontalSizeClass == .regular {
                            Spacer()
                        }

                        Menu {
                            ForEach(DiscoverSort.allCases) { option in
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
                            Label(sort.title, systemImage: "arrow.up.arrow.down")
                                .font(.subheadline.weight(.medium))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)
                        .liquidGlassCapsule(interactive: true)
                    }
                    .padding(.horizontal, horizontalSizeClass == .regular ? 24 : 16)

                    if isLoading && items.isEmpty {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 260)
                    } else if items.isEmpty {
                        ContentUnavailableView("No Items Found", systemImage: "film.stack", description: Text("Try switching the filter to All or Videos."))
                            .padding(.top, 60)
                    } else {
                        LazyVGrid(columns: columns, spacing: 20) {
                            ForEach(items) { item in
                                NavigationLink(value: item) {
                                    PosterCard(item: item)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, horizontalSizeClass == .regular ? 24 : 16)
                    }
                }
                .padding(.vertical, 12)
            }
            .background(Color(red: 0.04, green: 0.04, blue: 0.07).ignoresSafeArea())
            .navigationTitle("Discover")
            .navigationDestination(for: MediaItem.self) { item in
                ItemDetailView(item: item)
            }
            .task(id: "\(mediaType.rawValue)-\(sort.rawValue)") {
                await loadCatalog()
            }
        }
    }

    private func loadCatalog() async {
        isLoading = true
        defer { isLoading = false }
        if let fetched = try? await client.fetchCatalog(mediaType: mediaType, sort: sort) {
            items = fetched
        }
    }
}
