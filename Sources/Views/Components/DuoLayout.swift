import SwiftUI
import UIKit

enum DuoTheme {
    static let background = Color(red: 0.05, green: 0.05, blue: 0.06)
    static let surface = Color.white.opacity(0.06)
    static let surfaceElevated = Color.white.opacity(0.09)
    static let border = Color.white.opacity(0.09)
    static let accent = Color(red: 0.56, green: 0.44, blue: 0.98)
    static let accentSecondary = Color(red: 0.25, green: 0.72, blue: 1.0)
}

/// Container-width-driven layout metrics tailored to iPhone Duo's exact display geometry:
/// - Closed outer display (466x678 pt, 84pt trailing vertical bar -> ~382pt safe width)
/// - Open inner landscape (951x669 pt, 84pt trailing vertical bar -> ~867pt safe width, center fold)
/// - Open inner portrait (669x951 pt, horizontal bars -> 669pt safe width)
/// - Inner Split View (~380pt safe width)
enum DuoMetrics {
    static func horizontalPadding(for safeWidth: CGFloat) -> CGFloat {
        safeWidth >= 600 ? 22 : 16
    }

    static func gridSpacing(for safeWidth: CGFloat) -> CGFloat {
        safeWidth >= 600 ? 16 : 12
    }

    /// Prefers an even column count (4) on iPhone Duo's wide inner display so 2 columns sit cleanly
    /// on each side of the center hinge, 3 columns in upright portrait (matching physical card size),
    /// and 2 columns on the compact outer display and Split View.
    static func gridColumnCount(for safeWidth: CGFloat) -> Int {
        if safeWidth >= 740 { return 4 }
        if safeWidth >= 540 { return 3 }
        if safeWidth >= 280 { return 2 }
        return 1
    }

    /// Sizes horizontal carousel cards relative to the clear content width so cards never sit
    /// crushed underneath the trailing 84pt vertical bar on iPhone Duo closed or open landscape.
    static func carouselCardWidth(for safeWidth: CGFloat, isFeatured: Bool) -> CGFloat {
        let padding = horizontalPadding(for: safeWidth)
        let inner = max(240, safeWidth - padding * 2)

        if safeWidth >= 740 {
            // Open inner landscape (~867pt clear width):
            // Featured ("Continue Watching"): 2 lush full cards + generous 3rd card peek.
            // Standard rows (Years/Months): 3 crisp full cards sitting cleanly clear of the vertical bar.
            return isFeatured ? min(312, inner * 0.375) : min(262, (inner - 36) / 3.05)
        } else if safeWidth >= 540 {
            // Open inner portrait (~669pt clear width):
            // 2 full cards + clean 3rd card peek.
            return isFeatured ? min(300, inner * 0.48) : min(264, inner * 0.425)
        } else {
            // Closed outer display (~382pt clear width) or Split View:
            // 1 lush full card + deliberate preview peek of the next card before the vertical bar.
            return isFeatured ? min(276, inner * 0.78) : min(248, inner * 0.70)
        }
    }
}

// MARK: - MediaItem Display Helpers

extension MediaItem {
    var formattedRecordedDate: String? {
        guard let raw = PremiereDate ?? DateCreated else { return nil }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let date = iso.date(from: raw) ?? ISO8601DateFormatter().date(from: raw)
        guard let date else { return nil }
        let fmt = DateFormatter()
        fmt.dateStyle = .medium
        fmt.timeStyle = .none
        return fmt.string(from: date)
    }

    var remainingDurationText: String? {
        guard let totalSec = runtimeSeconds,
              let posTicks = UserData?.PlaybackPositionTicks,
              posTicks > 0, totalSec > 0 else { return nil }
        let watchedSec = Int(posTicks / 10_000_000)
        let remaining = max(0, totalSec - watchedSec)
        guard remaining > 15 else { return nil }
        let mins = remaining / 60
        let hours = mins / 60
        let remMins = mins % 60
        if hours > 0 { return "\(hours)h \(remMins)m left" }
        if mins > 0 { return "\(mins)m left" }
        return "\(remaining)s left"
    }

    var videoResolutionBadge: String? {
        guard let video = MediaSources?.first?.MediaStreams?.first(where: { $0.Type == "Video" }) else { return nil }
        if let height = video.Height {
            if height >= 2100 { return "4K" }
            if height >= 1000 { return "1080p" }
            if height >= 700 { return "720p" }
        }
        return nil
    }

    var cardSubtitle: String? {
        if isFolderItem {
            if let count = ChildCount, count > 0 {
                return count == 1 ? "1 item" : "\(count) items"
            }
            return isCollection ? "Collection" : "Folder"
        }
        if isPhoto {
            return formattedRecordedDate ?? "Photo"
        }
        if let rem = remainingDurationText {
            return rem
        }
        if let date = formattedRecordedDate {
            if let res = videoResolutionBadge {
                return "\(date) • \(res)"
            }
            return date
        }
        if let year = ProductionYear {
            return String(year)
        }
        return nil
    }
}

// MARK: - Lightweight Memory-Cached AsyncImage

final class DuoImageCache: @unchecked Sendable {
    static let shared = DuoImageCache()
    private let cache: NSCache<NSURL, UIImage> = {
        let c = NSCache<NSURL, UIImage>()
        c.countLimit = 240
        c.totalCostLimit = 90 * 1024 * 1024
        return c
    }()

    func image(for url: URL) -> UIImage? {
        cache.object(forKey: url as NSURL)
    }

    func store(_ image: UIImage, for url: URL) {
        let cost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
        cache.setObject(image, forKey: url as NSURL, cost: cost)
    }
}

struct CachedAsyncImage<Content: View, Placeholder: View>: View {
    let url: URL?
    @ViewBuilder let content: (Image) -> Content
    @ViewBuilder let placeholder: () -> Placeholder

    @State private var uiImage: UIImage?

    var body: some View {
        Group {
            if let uiImage {
                content(Image(uiImage: uiImage))
            } else {
                placeholder()
            }
        }
        .task(id: url) {
            await loadImage()
        }
    }

    private func loadImage() async {
        guard let url else {
            uiImage = nil
            return
        }
        if let cached = DuoImageCache.shared.image(for: url) {
            uiImage = cached
            return
        }

        do {
            let data: Data
            if url.isFileURL {
                data = try Data(contentsOf: url)
            } else {
                let (fetched, response) = try await URLSession.shared.data(from: url)
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    return
                }
                data = fetched
            }
            guard !Task.isCancelled, let decoded = UIImage(data: data) else { return }
            DuoImageCache.shared.store(decoded, for: url)
            uiImage = decoded
        } catch {
            // Keep placeholder on network or cancellation error
        }
    }
}

// MARK: - Fold-Aware Adaptive Media Grid

struct DuoAdaptiveGrid<Item: Identifiable, Cell: View>: View {
    let items: [Item]
    let safeWidth: CGFloat
    @ViewBuilder let cell: (Item) -> Cell

    private var columnCount: Int {
        DuoMetrics.gridColumnCount(for: safeWidth)
    }

    private var spacing: CGFloat {
        DuoMetrics.gridSpacing(for: safeWidth)
    }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: spacing, alignment: .top), count: columnCount)
    }

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: spacing + 6) {
            ForEach(items) { item in
                cell(item)
            }
        }
        .padding(.horizontal, DuoMetrics.horizontalPadding(for: safeWidth))
    }
}

extension View {
    /// Measures the clear horizontal width available to content inside navigation/tab containers.
    /// SwiftUI already excludes iPhone Duo's asymmetric vertical bar inset from ScrollView bounds.
    func measureClearWidth(_ width: Binding<CGFloat>) -> some View {
        self.onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            if newWidth > 0 {
                width.wrappedValue = newWidth
            }
        }
    }
}
