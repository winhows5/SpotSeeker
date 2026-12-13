import SwiftUI
import CoreLocation

// Form for turning the images picked in an album into a new series
struct CreateSeriesView: View {
    let assetNames: [String]
    let onCreate: (UserSeries) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var titles: [String]
    @State private var coverIndex = 0
    @State private var locationIndex = 0
    // GPS position of each image, read once on appear; nil = no location data
    @State private var coordinates: [CLLocationCoordinate2D?]

    init(assetNames: [String], onCreate: @escaping (UserSeries) -> Void) {
        self.assetNames = assetNames
        self.onCreate = onCreate
        _titles = State(initialValue: assetNames)
        _coordinates = State(initialValue: Array(repeating: nil, count: assetNames.count))
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Series name") {
                    TextField("e.g. Tokyo pilgrimage", text: $name)
                }

                Section("Image names") {
                    ForEach(assetNames.indices, id: \.self) { index in
                        HStack(spacing: 12) {
                            Thumbnail(assetName: assetNames[index], size: 44)
                            TextField(assetNames[index], text: $titles[index])
                        }
                    }
                }

                Section {
                    ImageChooser(assetNames: assetNames, selection: $coverIndex)
                } header: {
                    Text("Cover")
                } footer: {
                    Text("Shown as the series' small image in the list.")
                }

                Section {
                    ImageChooser(assetNames: assetNames, selection: $locationIndex, badges: coordinates.map { $0 != nil })
                } header: {
                    Text("Location")
                } footer: {
                    if let coordinate = coordinates[locationIndex] {
                        Label(PhotoGPS.format(coordinate), systemImage: "location.fill")
                    } else {
                        Label("This image has no location data.", systemImage: "location.slash")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color(red: 0.08, green: 0.08, blue: 0.11).ignoresSafeArea())
            .navigationTitle("New Series")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create", action: create)
                        .disabled(trimmedName.isEmpty)
                }
            }
            .onAppear(perform: loadCoordinates)
        }
    }

    private func loadCoordinates() {
        let names = assetNames
        DispatchQueue.global(qos: .userInitiated).async {
            let found = names.map { PhotoGPS.coordinate(ofAsset: $0) }
            DispatchQueue.main.async {
                coordinates = found
                // Default the location to the first image that has one
                if coordinates[locationIndex] == nil, let first = found.firstIndex(where: { $0 != nil }) {
                    locationIndex = first
                }
            }
        }
    }

    private func create() {
        let images = assetNames.indices.map { index -> SeriesImage in
            let title = titles[index].trimmingCharacters(in: .whitespacesAndNewlines)
            return SeriesImage(assetName: assetNames[index], title: title.isEmpty ? assetNames[index] : title)
        }
        let coordinate = coordinates[locationIndex]
        let series = UserSeries(
            id: UUID(),
            name: trimmedName,
            createdAt: Date(),
            images: images,
            coverIndex: coverIndex,
            locationIndex: locationIndex,
            latitude: coordinate?.latitude,
            longitude: coordinate?.longitude
        )
        SeriesStore.shared.add(series)
        dismiss()
        onCreate(series)
    }
}

// Horizontal row of thumbnails; tapping one selects it
private struct ImageChooser: View {
    let assetNames: [String]
    @Binding var selection: Int
    // Per image: true shows a location pin, false a crossed-out pin; nil shows nothing
    var badges: [Bool]? = nil

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(assetNames.indices, id: \.self) { index in
                    let isSelected = index == selection
                    Button {
                        selection = index
                    } label: {
                        Thumbnail(assetName: assetNames[index], size: 64)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(isSelected ? Color.white : Color.clear, lineWidth: 3)
                            )
                            .overlay(alignment: .topTrailing) {
                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.white, Color.accentColor)
                                        .padding(3)
                                }
                            }
                            .overlay(alignment: .bottomLeading) {
                                if let badges = badges, badges.indices.contains(index) {
                                    Image(systemName: badges[index] ? "location.fill" : "location.slash")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundColor(.white)
                                        .padding(4)
                                        .background(Circle().fill(Color.black.opacity(0.6)))
                                        .padding(3)
                                }
                            }
                            .opacity(isSelected ? 1 : 0.6)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 6)
        }
    }
}

struct Thumbnail: View {
    let assetName: String
    let size: CGFloat

    var body: some View {
        Color.white.opacity(0.08)
            .frame(width: size, height: size)
            .overlay(RasterTemplateView(assetName: assetName).scaledToFill())
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}
