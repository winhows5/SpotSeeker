import SwiftUI

private let albumBackground = LinearGradient(
    colors: [
        Color(red: 0.12, green: 0.12, blue: 0.16),
        Color(red: 0.06, green: 0.06, blue: 0.10)
    ],
    startPoint: .topLeading,
    endPoint: .bottomTrailing
)

// All series: the bundled DemoSeries, then the ones the user created
struct ImageSeriesView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = SeriesStore.shared
    private let demoItems = TemplateItem.loadAvailableTemplates()

    var body: some View {
        ZStack {
            albumBackground.ignoresSafeArea()

            List {
                NavigationLink(value: AppRoute.series) {
                    SeriesRow(name: "DemoSeries", coverAssetName: demoItems.first?.assetName, count: demoItems.count, location: nil)
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

                ForEach(store.series) { series in
                    NavigationLink(value: AppRoute.userSeries(series.id)) {
                        SeriesRow(
                            name: series.name,
                            coverAssetName: series.coverAssetName,
                            count: series.images.count,
                            location: series.coordinate.map(PhotoGPS.format)
                        )
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            }
            .scrollContentBackground(.hidden)
            .listStyle(.plain)
        }
        .navigationTitle("Image Series")
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .foregroundColor(.white)
                }
            }
        }
    }
}

private struct SeriesRow: View {
    let name: String
    let coverAssetName: String?
    let count: Int
    let location: String?

    var body: some View {
        HStack(spacing: 12) {
            if let cover = coverAssetName {
                Thumbnail(assetName: cover, size: 52)
            } else {
                Image(systemName: "photo")
                    .foregroundColor(.white)
                    .frame(width: 52, height: 52)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(name)
                    .foregroundColor(.white)
                    .font(.system(size: 18, weight: .semibold))
                    .lineLimit(1)
                HStack(spacing: 8) {
                    Text("\(count) images")
                    if let location = location {
                        HStack(spacing: 3) {
                            Image(systemName: "location.fill")
                                .font(.system(size: 10))
                            Text(location)
                        }
                        .lineLimit(1)
                    }
                }
                .foregroundColor(.white.opacity(0.7))
                .font(.system(size: 13))
            }
            Spacer()
        }
    }
}

struct AlbumEntry: Identifiable {
    let id: Int
    let assetName: String
    let title: String
}

// Grid of a series' images. In Select mode, picked images can be made into a new series.
struct SeriesAlbumView: View {
    let title: String
    let entries: [AlbumEntry]
    // Image names under the cells; off for the demo, whose names are just file names
    var showsTitles = false

    @EnvironmentObject private var router: AppRouter
    @State private var isSelecting = false
    // In tap order, which becomes the order of the new series
    @State private var selection: [Int] = []
    @State private var isCreating = false

    private let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 12), count: 3)

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            albumBackground.ignoresSafeArea()

            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(entries) { entry in
                        cell(entry)
                    }
                }
                .padding(16)
                // Keep the last row clear of the Create button
                .padding(.bottom, isSelecting ? 80 : 0)
            }

            if isSelecting {
                Button {
                    isCreating = true
                } label: {
                    Label(selection.isEmpty ? "Create Series" : "Create Series (\(selection.count))",
                          systemImage: "rectangle.stack.badge.plus")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(selection.isEmpty ? .white.opacity(0.4) : .black)
                        .padding(.horizontal, 18)
                        .frame(height: 50)
                        .background(Capsule().fill(selection.isEmpty ? Color.white.opacity(0.15) : Color.white))
                }
                .disabled(selection.isEmpty)
                .padding(20)
            }
        }
        .navigationTitle(isSelecting ? (selection.isEmpty ? "Select Images" : "\(selection.count) Selected") : title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(isSelecting ? "Cancel" : "Select") {
                    isSelecting.toggle()
                    selection = []
                }
                .foregroundColor(.white)
            }
        }
        .sheet(isPresented: $isCreating) {
            CreateSeriesView(assetNames: selectedAssetNames) { series in
                isSelecting = false
                selection = []
                // Open the new series, with the series list behind it for Back
                router.path = [.seriesList, .userSeries(series.id)]
            }
        }
    }

    private var selectedAssetNames: [String] {
        selection.compactMap { id in entries.first { $0.id == id }?.assetName }
    }

    private func cell(_ entry: AlbumEntry) -> some View {
        let order = selection.firstIndex(of: entry.id)
        return VStack(spacing: 4) {
            // Fixed-size cell with the image filled into it; sizing the image
            // itself lets wide photos grow past the column and break the grid
            Color.clear
                .frame(height: 100)
                .frame(maxWidth: .infinity)
                .overlay(RasterTemplateView(assetName: entry.assetName).scaledToFill())
                .clipped()
                .overlay(isSelecting && order == nil ? Color.black.opacity(0.25) : Color.clear)
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(order != nil ? Color.white : Color.clear, lineWidth: 3)
                )
                .overlay(alignment: .topTrailing) {
                    if isSelecting {
                        SelectionBadge(number: order.map { $0 + 1 })
                            .padding(6)
                    }
                }
            if showsTitles {
                Text(entry.title)
                    .font(.system(size: 12))
                    .foregroundColor(.white.opacity(0.8))
                    .lineLimit(1)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard isSelecting else { return }
            if let order = order {
                selection.remove(at: order)
            } else {
                selection.append(entry.id)
            }
        }
    }
}

// Empty ring when unselected; filled with the pick order when selected
private struct SelectionBadge: View {
    let number: Int?

    var body: some View {
        ZStack {
            Circle()
                .fill(number == nil ? Color.black.opacity(0.3) : Color.white)
            Circle()
                .stroke(Color.white, lineWidth: 1.5)
            if let number = number {
                Text("\(number)")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.black)
            }
        }
        .frame(width: 22, height: 22)
    }
}

extension SeriesAlbumView {
    static func demo(_ items: [TemplateItem]) -> SeriesAlbumView {
        SeriesAlbumView(title: "DemoSeries", entries: items.map { AlbumEntry(id: $0.id, assetName: $0.assetName, title: $0.assetName) })
    }
}

// A user-created series, looked up by id so it reflects the stored copy
struct UserSeriesAlbumView: View {
    let id: UUID
    @ObservedObject private var store = SeriesStore.shared

    var body: some View {
        if let series = store.series(withId: id) {
            SeriesAlbumView(
                title: series.name,
                entries: series.images.enumerated().map { AlbumEntry(id: $0.offset, assetName: $0.element.assetName, title: $0.element.title) },
                showsTitles: true
            )
        } else {
            Text("This series no longer exists.")
                .foregroundColor(.white.opacity(0.7))
        }
    }
}
