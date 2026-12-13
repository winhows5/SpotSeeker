import SwiftUI
import UIKit
import CoreLocation

struct FeedItem: Identifiable {
    let id = UUID()
    let author: String
    let avatarSymbol: String
    let text: String
    let images: [UIImage]
    let date: Date
    let tags: [String]
    let location: String
    // Fake spot of the post; distance to you is measured from here
    var coordinate: CLLocationCoordinate2D? = nil
}

// Loads its data in onAppear, not init: the camera page constructs this view as a
// NavigationLink destination on every re-render (e.g. each carousel selection change),
// so any disk I/O in init would run repeatedly while the user scrolls.
struct FeedsView: View {
    @State private var items: [FeedItem] = []
    @State private var selectedTag: String?
    @State private var showSearch = false
    @State private var searchQuery: String = ""
    private let allTags = ["all","nearby","travel","college","movie"]

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.12, green: 0.12, blue: 0.16),
                    Color(red: 0.06, green: 0.06, blue: 0.10)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 8) {
                HStack {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(allTags, id: \.self) { tag in
                                Button {
                                    if selectedTag == tag { selectedTag = nil } else { selectedTag = tag }
                                } label: {
                                    Text(tag)
                                        .foregroundColor(.white)
                                        .font(.system(size: 14, weight: .semibold))
                                        .padding(.vertical, 6)
                                        .padding(.horizontal, 12)
                                        .background((selectedTag == tag ? Color.white.opacity(0.25) : Color.white.opacity(0.12)))
                                        .cornerRadius(16)
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                    }
                    Button {
                        showSearch = true
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.white)
                            .frame(width: 36, height: 36)
                    }
                    .padding(.trailing, 12)
                }
                ScrollView {
                    let columns = [GridItem(.flexible()), GridItem(.flexible())]
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(filtered(items)) { item in
                            NavigationLink(destination: PostGalleryView(images: item.images, text: item.text, showForward: true)) {
                                VStack(alignment: .leading, spacing: 8) {
                                    FeedCover(image: item.images.first)
                                    HStack(spacing: 8) {
                                        Image(systemName: item.avatarSymbol)
                                            .foregroundColor(.white.opacity(0.7))
                                        Text(item.author)
                                            .foregroundColor(.white.opacity(0.7))
                                            .font(.system(size: 14, weight: .semibold))
                                            .lineLimit(1)
                                        Spacer(minLength: 4)
                                        if let distance = distanceText(to: item.coordinate) {
                                            Label(distance, systemImage: "location.fill")
                                                .labelStyle(DistanceLabelStyle())
                                        }
                                    }
                                    Text(item.text)
                                        .foregroundColor(.white.opacity(0.95))
                                        .font(.system(size: 14))
                                        .lineLimit(2)
                                }
                            }
                        }
                    }
                    .padding(12)
                }
            }
        }
        .navigationTitle("发现")
        // Navigation happens through the bottom bar instead
        .navigationBarBackButtonHidden(true)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            MainTabBar(current: .feeds)
        }
        .sheet(isPresented: $showSearch) {
            SearchSheet(query: $searchQuery, onClose: { showSearch = false })
        }
        .onAppear {
            // Reload on every appearance so posts published or deleted elsewhere show up
            origin = LocationProvider.shared.lastKnownLocation ?? FeedsView.fallbackOrigin
            items = FeedsView.buildFeed(around: origin)
        }
    }

    // Where distances are measured from: your last known position, else a default spot
    @State private var origin = FeedsView.fallbackOrigin
    static let fallbackOrigin = CLLocation(latitude: 39.9087, longitude: 116.3975)

    private func distanceText(to coordinate: CLLocationCoordinate2D?) -> String? {
        guard let coordinate = coordinate else { return nil }
        let meters = origin.distance(from: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude))
        return meters < 1000
            ? "\(Int((meters / 10).rounded()) * 10) m"
            : String(format: "%.1f km", meters / 1000)
    }

    // Fake spot `east`/`north` kilometres from the origin
    static func offset(_ origin: CLLocation, east: Double, north: Double) -> CLLocationCoordinate2D {
        let lat = origin.coordinate.latitude + north / 111.32
        let lon = origin.coordinate.longitude + east / (111.32 * cos(origin.coordinate.latitude * .pi / 180))
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }

    // Demo posts get fake spots placed around `origin`, so they read as nearby
    static func buildFeed(around origin: CLLocation) -> [FeedItem] {
        var out: [FeedItem] = []
        let meUser = UsersStore.currentUser()
        let me = PostsStore.loadPosts().map { p in
            FeedItem(author: meUser.nickname, avatarSymbol: meUser.avatarSymbol, text: p.text, images: p.images, date: p.date, tags: inferTags(text: p.text), location: p.location, coordinate: offset(origin, east: 0.3, north: 0.4))
        }
        out.append(contentsOf: me)
        let imgs = demoImages(limit: 9)
        let a1 = Array(imgs.prefix(3))
        let a2 = Array(imgs.dropFirst(3).prefix(3))
        let a3 = Array(imgs.dropFirst(6).prefix(3))
        let others = UsersStore.loadUsers().filter { $0.id != UsersStore.currentUserId() }
        if let li = others.first(where: { $0.id == "u_li" }) {
            out.append(FeedItem(author: li.nickname, avatarSymbol: li.avatarSymbol, text: "北京周末随拍", images: a1, date: Date().addingTimeInterval(-7200), tags: ["nearby"], location: "北京", coordinate: offset(origin, east: 1.9, north: 2.5)))
            out.append(FeedItem(author: li.nickname, avatarSymbol: li.avatarSymbol, text: "美食记录", images: a2, date: Date().addingTimeInterval(-10800), tags: [], location: "北京", coordinate: offset(origin, east: -4.2, north: 6.8)))
            out.append(FeedItem(author: li.nickname, avatarSymbol: li.avatarSymbol, text: "夜景", images: a3, date: Date().addingTimeInterval(-14400), tags: ["nearby"], location: "北京", coordinate: offset(origin, east: 0.5, north: -0.6)))
        }
        if let zhao = others.first(where: { $0.id == "u_zhao" }) {
            out.append(FeedItem(author: zhao.nickname, avatarSymbol: zhao.avatarSymbol, text: "旅行图集", images: a1, date: Date().addingTimeInterval(-3600), tags: ["travel"], location: "上海", coordinate: offset(origin, east: 18.0, north: -24.5)))
            out.append(FeedItem(author: zhao.nickname, avatarSymbol: zhao.avatarSymbol, text: "模板试拍", images: a2, date: Date().addingTimeInterval(-5400), tags: [], location: "上海", coordinate: offset(origin, east: -3.1, north: -1.4)))
            out.append(FeedItem(author: zhao.nickname, avatarSymbol: zhao.avatarSymbol, text: "夜色街头", images: a3, date: Date().addingTimeInterval(-7200), tags: ["nearby"], location: "上海", coordinate: offset(origin, east: 1.2, north: 0.9)))
        }
        return out
    }

    static func demoImages(limit: Int) -> [UIImage] {
        TemplateItem.loadAvailableTemplates()
            .prefix(limit)
            .compactMap { TemplateImageCache.full(named: $0.assetName) }
    }

    func filtered(_ base: [FeedItem]) -> [FeedItem] {
        let baseList: [FeedItem]
        if let t = selectedTag, t != "all" {
            baseList = base.filter { $0.tags.contains(t) }
        } else {
            baseList = base
        }
        let searched = searchQuery.isEmpty
            ? baseList
            : baseList.filter {
                $0.text.localizedCaseInsensitiveContains(searchQuery)
                || $0.author.localizedCaseInsensitiveContains(searchQuery)
                || $0.location.localizedCaseInsensitiveContains(searchQuery)
            }
        return searched.sorted { $0.date > $1.date }
    }

    static func inferTags(text: String) -> [String] {
        var tags: [String] = []
        if text.localizedCaseInsensitiveContains("旅行") || text.localizedCaseInsensitiveContains("travel") { tags.append("travel") }
        if text.localizedCaseInsensitiveContains("大学") || text.localizedCaseInsensitiveContains("校园") || text.localizedCaseInsensitiveContains("college") { tags.append("college") }
        if text.localizedCaseInsensitiveContains("电影") || text.localizedCaseInsensitiveContains("movie") { tags.append("movie") }
        if text.localizedCaseInsensitiveContains("北京") || text.localizedCaseInsensitiveContains("周末") || text.localizedCaseInsensitiveContains("夜景") || text.localizedCaseInsensitiveContains("夜色") || text.localizedCaseInsensitiveContains("nearby") { tags.append("nearby") }
        return tags
    }
}

private struct DistanceLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 2) {
            configuration.icon.font(.system(size: 9))
            configuration.title.font(.system(size: 12, weight: .medium))
        }
        .foregroundColor(.white.opacity(0.6))
        .lineLimit(1)
        .fixedSize()
    }
}

struct SearchSheet: View {
    @Binding var query: String
    var onClose: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                TextField("搜索", text: $query)
                    .padding(14)
                    .background(Color.white.opacity(0.12))
                    .cornerRadius(10)
                    .foregroundColor(.white)
                Spacer()
            }
            .padding(16)
            .background(
                LinearGradient(
                    colors: [
                        Color(red: 0.12, green: 0.12, blue: 0.16),
                        Color(red: 0.06, green: 0.06, blue: 0.10)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
            )
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { onClose() }
                        .foregroundColor(.white)
                }
            }
        }
    }
}

struct FeedCover: View {
    let image: UIImage?
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if let image = image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: 200)
                        .clipped()
                } else {
                    Rectangle()
                        .fill(Color.white.opacity(0.08))
                        .frame(width: proxy.size.width, height: 200)
                }
            }
        }
        .frame(height: 200)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

struct PostGalleryView: View {
    let images: [UIImage]
    let text: String
    var onDelete: (() -> Void)?
    var showForward: Bool = false
    @Environment(\.dismiss) private var dismiss
    @State private var index: Int = 0
    @State private var showShare = false
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            TabView(selection: $index) {
                ForEach(Array(images.enumerated()), id: \.offset) { i, img in
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .tag(i)
                        .background(Color.black)
                        .ignoresSafeArea()
                }
            }
            .tabViewStyle(PageTabViewStyle(indexDisplayMode: .automatic))
            .padding(.bottom, 80)
            VStack {
                Spacer()
                Text(text)
                    .foregroundColor(.white)
                    .font(.system(size: 16))
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.black.opacity(0.45))
            }
            .padding(.bottom, 80)
            .ignoresSafeArea(edges: .bottom)
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Group {
                    if showForward {
                        Button("Forward") { showShare = true }
                            .foregroundColor(.white)
                    } else if let onDelete = onDelete {
                        Button("Delete") {
                            onDelete()
                            dismiss()
                        }
                        .foregroundColor(.red)
                    }
                }
            }
        }
        .sheet(isPresented: $showShare) {
            ActivityView(items: shareItems())
        }
    }
    private func shareItems() -> [Any] {
        var items: [Any] = []
        if images.indices.contains(index) {
            items.append(images[index])
        }
        if !text.isEmpty {
            items.append(text)
        }
        return items
    }
}

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
