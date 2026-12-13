import SwiftUI
import UIKit

struct TemplateItem: Identifiable {
    let id: Int
    let assetName: String
}

extension TemplateItem {
    static func loadAvailableTemplates() -> [TemplateItem] {
        var set = Set<String>()
        for ext in ["jpg","jpeg","png","heic"] {
            if let urls = Bundle.main.urls(forResourcesWithExtension: ext, subdirectory: "ImageSeries/DemoSeries") {
                for u in urls { set.insert(u.deletingPathExtension().lastPathComponent) }
            }
        }
        let names = Array(set).sorted()
        return names.enumerated().map { TemplateItem(id: $0.offset, assetName: $0.element) }
    }
}

// In-memory cache for template images. Strip items re-render on every scroll
// tick, so they must never hit the disk or decode a full-size photo in body.
enum TemplateImageCache {
    private static let cache = NSCache<NSString, UIImage>()

    // Small decoded version for strip circles and the shutter (max 240px ≈ 80pt @3x)
    static func thumbnail(named assetName: String) -> UIImage? {
        image(named: assetName, maxDimension: 240, keyPrefix: "thumb")
    }

    // Full-size version for the alignment overlay and feed covers
    static func full(named assetName: String) -> UIImage? {
        image(named: assetName, maxDimension: nil, keyPrefix: "full")
    }

    private static func image(named assetName: String, maxDimension: CGFloat?, keyPrefix: String) -> UIImage? {
        let key = "\(keyPrefix):\(assetName)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let url = fileURL(for: assetName),
              let data = try? Data(contentsOf: url),
              var image = UIImage(data: data) else { return nil }
        if let maxDimension = maxDimension {
            image = downscaled(image, maxDimension: maxDimension)
        }
        cache.setObject(image, forKey: key)
        return image
    }

    // The image file on disk: the Application Support copy, else the bundled one
    static func fileURL(for assetName: String) -> URL? {
        let fm = FileManager.default
        if let appSupportURL = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            for ext in ["jpg", "jpeg", "png", "heic"] {
                let u = appSupportURL.appendingPathComponent("ImageSeries/DemoSeries/\(assetName).\(ext)")
                if fm.fileExists(atPath: u.path) { return u }
            }
        }
        for ext in ["jpg", "jpeg", "png", "heic"] {
            if let u = Bundle.main.url(forResource: assetName, withExtension: ext, subdirectory: "ImageSeries/DemoSeries") { return u }
            if let u = Bundle.main.url(forResource: assetName, withExtension: ext) { return u }
        }
        return nil
    }

    private static func downscaled(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let maxSide = max(image.size.width, image.size.height)
        guard maxSide > maxDimension else { return image }
        let ratio = maxDimension / maxSide
        let target = CGSize(width: image.size.width * ratio, height: image.size.height * ratio)
        return UIGraphicsImageRenderer(size: target).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}

struct RasterTemplateView: View {
    let assetName: String

    var body: some View {
        if let img = TemplateImageCache.thumbnail(named: assetName) {
            Image(uiImage: img)
                .resizable()
                .scaledToFit()
        } else {
            Color.clear
        }
    }
}

// Drives the template carousel. The strip draws from `position` (the fractional
// index under the shutter) and a drag area anywhere on the camera screen moves it,
// so swiping is not limited to the thin strip itself.
//
// Owned with @State by the camera page, which therefore does not observe it: drag
// updates re-render only the strip, not the whole camera page.
final class CarouselController: ObservableObject {
    // Distance between neighbouring items, in points
    static let step: CGFloat = 80

    @Published private(set) var position: CGFloat = 0

    private(set) var selectedIndex: Int?
    private var itemCount = 0
    private var onIndexChange: ((Int) -> Void)?
    private var dragStart: CGFloat = 0
    private var isHorizontalDrag: Bool?

    func configure(itemCount: Int, onIndexChange: @escaping (Int) -> Void) {
        self.itemCount = itemCount
        self.onIndexChange = onIndexChange
        if selectedIndex == nil, itemCount > 0 {
            select(0, animated: false)
        }
    }

    func select(_ index: Int, animated: Bool) {
        guard itemCount > 0 else { return }
        let index = min(max(index, 0), itemCount - 1)
        report(index)
        if animated {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                position = CGFloat(index)
            }
        } else {
            position = CGFloat(index)
        }
    }

    func dragChanged(_ value: DragGesture.Value) {
        guard itemCount > 0 else { return }
        if isHorizontalDrag == nil {
            // Lock the axis on the first movement so vertical drags don't nudge the strip
            isHorizontalDrag = abs(value.translation.width) >= abs(value.translation.height)
            dragStart = CGFloat(selectedIndex ?? 0)
        }
        guard isHorizontalDrag == true else { return }
        position = rubberBanded(dragStart - value.translation.width / Self.step)
        // Update the selection live so the shutter thumbnail follows the finger
        report(min(max(Int(position.rounded()), 0), itemCount - 1))
    }

    func dragEnded(_ value: DragGesture.Value) {
        defer { isHorizontalDrag = nil }
        guard isHorizontalDrag == true else { return }
        // Use the predicted end so a flick carries on past several items
        let projected = dragStart - value.predictedEndTranslation.width / Self.step
        select(Int(projected.rounded()), animated: true)
    }

    private func report(_ index: Int) {
        guard index != selectedIndex else { return }
        selectedIndex = index
        onIndexChange?(index)
    }

    // Past either end the strip follows the finger at a third of the speed
    private func rubberBanded(_ raw: CGFloat) -> CGFloat {
        let last = CGFloat(itemCount - 1)
        if raw < 0 { return raw / 3 }
        if raw > last { return last + (raw - last) / 3 }
        return raw
    }
}

// Full-size transparent layer that turns horizontal drags into carousel movement
struct CarouselDragArea: View {
    let controller: CarouselController

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { controller.dragChanged($0) }
                    .onEnded { controller.dragEnded($0) }
            )
    }
}

// The circles of the template carousel. Purely visual: drags are handled by
// CarouselDragArea, so touches pass through to it.
struct TemplateStrip: View {
    let items: [TemplateItem]
    @ObservedObject var controller: CarouselController

    // The centered shutter (80pt) is wider than an item (52pt), so items are pushed
    // outward: no push at the center (hidden behind the shutter) or at the edges,
    // strongest for the shutter's direct neighbours.
    private let spreadFactor: CGFloat = 100

    var body: some View {
        GeometryReader { geo in
            let centerX = geo.size.width / 2
            let halfWidth = max(centerX, 1)
            ZStack {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    let distance = (CGFloat(index) - controller.position) * CarouselController.step
                    if abs(distance) < halfWidth + CarouselController.step {
                        let signedNorm = max(min(distance / halfWidth, 1), -1)
                        let normalized = abs(signedNorm)
                        RasterTemplateView(assetName: item.assetName)
                            .scaledToFill()
                            .frame(width: 52, height: 52)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 1))
                            .scaleEffect(1.0 - 0.5 * normalized)
                            // Invisible at dead center so it vanishes behind the shutter,
                            // fully opaque beyond a quarter of the half-width
                            .opacity(min(normalized / 0.25, 1))
                            .position(
                                x: centerX + distance + signedNorm * (1 - normalized) * spreadFactor,
                                y: geo.size.height / 2
                            )
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}
