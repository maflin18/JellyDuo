import SwiftUI

struct DiscoverView: View {
    @Environment(JellyfinClient.self) private var client
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var mediaType: DiscoverMediaType = .movie
    @State private var sort: DiscoverSort = .dateCreated
    @State private var items: [MediaItem] = []
    @State private var isLoading = false

    private var columns: [GridItem] {
        let minWidth: CGFloat = horizontalSizeClass == .regular ? 145 : 108
        return [GridItem(.adaptive(minimum: minWidth, maximum: 190), spacing: 14)]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    LiquidGlassGroup(spacing: 10) {
                        HStack(spacing: 10) {
                            Picker("Type", selection: $mediaType) {
                                ForEach(DiscoverMediaType.allCases) { type in
                                    Text(type.title).tag(type)
                                }
                            }
                            .pickerStyle(.segmented)
                            .frame(maxWidth: 220)

                            Spacer()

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
                    }
                    .padding(.horizontal)

                    if isLoading && items.isEmpty {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 240)
                    } else {
                        LazyVGrid(columns: columns, spacing: 18) {
                            ForEach(items) { item in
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
