import Foundation
import CoreLocation
import ImageIO

struct SeriesImage: Codable, Hashable {
    var assetName: String
    var title: String
}

// A series the user put together from album images
struct UserSeries: Codable, Identifiable, Hashable {
    let id: UUID
    var name: String
    var createdAt: Date
    var images: [SeriesImage]
    // The small image shown for the series in the list
    var coverIndex: Int
    // The image whose GPS position stands for the series' location
    var locationIndex: Int
    var latitude: Double?
    var longitude: Double?

    var coverAssetName: String? {
        images.indices.contains(coverIndex) ? images[coverIndex].assetName : images.first?.assetName
    }

    var coordinate: CLLocationCoordinate2D? {
        guard let latitude = latitude, let longitude = longitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

// Keeps user-created series in Application Support/series.json
final class SeriesStore: ObservableObject {
    static let shared = SeriesStore()

    @Published private(set) var series: [UserSeries] = []

    private let fileURL: URL? = FileManager.default
        .urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
        .appendingPathComponent("series.json")

    private init() {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return }
        do {
            series = try JSONDecoder().decode([UserSeries].self, from: data)
        } catch {
            print("[SeriesStore] Failed to read series: \(error)")
        }
    }

    func series(withId id: UUID) -> UserSeries? {
        series.first { $0.id == id }
    }

    func add(_ newSeries: UserSeries) {
        series.insert(newSeries, at: 0)
        save()
    }

    private func save() {
        guard let url = fileURL else { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(series).write(to: url, options: .atomic)
        } catch {
            print("[SeriesStore] Failed to save series: \(error)")
        }
    }
}

enum PhotoGPS {
    // Position stored in an image file's EXIF GPS block, if any
    static func coordinate(ofAsset assetName: String) -> CLLocationCoordinate2D? {
        guard let url = TemplateImageCache.fileURL(for: assetName),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let gps = properties[kCGImagePropertyGPSDictionary] as? [CFString: Any],
              var latitude = gps[kCGImagePropertyGPSLatitude] as? Double,
              var longitude = gps[kCGImagePropertyGPSLongitude] as? Double else { return nil }
        if (gps[kCGImagePropertyGPSLatitudeRef] as? String) == "S" { latitude = -latitude }
        if (gps[kCGImagePropertyGPSLongitudeRef] as? String) == "W" { longitude = -longitude }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    static func format(_ coordinate: CLLocationCoordinate2D) -> String {
        String(format: "%.5f, %.5f", coordinate.latitude, coordinate.longitude)
    }
}
