//
//  ContentView.swift
//  SpotSeeker
//
//  Created by Wenhao.Wang on 7/5/25.
//

import SwiftUI
import PhotosUI
import UIKit
import CoreLocation

struct ContentView: View {
    @StateObject private var router = AppRouter()
    private let locationProvider = LocationProvider.shared
    // @State, not @StateObject: the page must not re-render on every drag frame
    @State private var carousel = CarouselController()
    @State private var capturedImage: UIImage?
    // Where the photo was taken, read at shutter press; nil if no recent fix
    @State private var capturedLocation: CLLocation?
    @State private var overlayImage: UIImage?
    @State private var isImagePickerPresented = false
    @State private var takePicture = false
    @State private var showingSaveAlert = false
    @State private var saveMessage = ""
    @State private var selectedTemplateId: Int? = nil
    @State private var templates: [TemplateItem] = TemplateItem.loadAvailableTemplates()
    @State private var useFrontCamera = false
    @State private var isFlashDisabled = true

    private var selectedTemplate: TemplateItem? {
        selectedTemplateId.flatMap { id in templates.first(where: { $0.id == id }) }
    }

    private var overlayLabel: String {
        if overlayImage != nil { return "Custom Photo" }
        return selectedTemplate?.assetName ?? "Select Template"
    }

    // Opens the current overlay's series on top of the series list, so going back
    // from the album lands on the list. A picked photo belongs to no series.
    // All bundled templates belong to the one DemoSeries for now.
    private func openOverlaySeries() {
        router.path = overlayImage == nil ? [.seriesList, .series] : [.seriesList]
    }

    // Reference image to line the shot up against: a picked photo wins over the template
    private var referenceImage: UIImage? {
        if let overlayImage = overlayImage { return overlayImage }
        return selectedTemplate.flatMap { TemplateImageCache.full(named: $0.assetName) }
    }

    @ViewBuilder
    private var referenceOverlay: some View {
        if let image = referenceImage {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .opacity(0.5)
        }
    }

    // Largest rect with the reference's aspect ratio that fits the screen, centered.
    // The overlay is drawn in it and the saved photo is cropped to it, so the result
    // has exactly the reference's framing.
    private func captureFrame(in size: CGSize) -> CGRect? {
        guard let image = referenceImage,
              image.size.width > 0, image.size.height > 0,
              size.width > 0, size.height > 0 else { return nil }
        let aspect = image.size.width / image.size.height
        let width = min(size.width, size.height * aspect)
        let height = width / aspect
        return CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2, width: width, height: height)
    }

    var body: some View {
        NavigationStack(path: $router.path) {
            Group {
                if let capturedImage = capturedImage {
                    reviewScreen(capturedImage)
                } else {
                    cameraScreen
                }
            }
            .navigationDestination(for: AppRoute.self) { route in
                switch route {
                case .feeds: FeedsView()
                case .account: ProfileView()
                case .seriesList: ImageSeriesView()
                case .series: SeriesAlbumView.demo(templates)
                case .userSeries(let id): UserSeriesAlbumView(id: id)
                }
            }
        }
        .environmentObject(router)
        .alert("Save Status", isPresented: $showingSaveAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveMessage)
        }
        .onAppear {
            TemplateStorage.persistBundledTemplates()
            carousel.configure(itemCount: templates.count) { index in
                selectedTemplateId = templates[index].id
                overlayImage = nil
            }
        }
    }

    // Reference on top, captured photo below, to compare the result
    private func reviewScreen(_ capturedImage: UIImage) -> some View {
        VStack(spacing: 8) {
            GeometryReader { proxy in
                VStack(spacing: 8) {
                    Spacer()
                    referenceOverlay
                        .frame(height: proxy.size.height * 0.4)
                        .frame(maxWidth: .infinity)
                    Image(uiImage: capturedImage)
                        .resizable()
                        .scaledToFit()
                        .frame(height: proxy.size.height * 0.4)
                        .frame(maxWidth: .infinity)
                    Spacer()
                }
            }

            Label(capturedLocation.map(Self.formatCoordinate) ?? "No location", systemImage: capturedLocation == nil ? "location.slash" : "location.fill")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.8))

            HStack {
                Button("Take Another Photo") {
                    self.capturedImage = nil
                    capturedLocation = nil
                }
                .padding()

                Button("Save Photo") {
                    PhotoLibrarySaver.save(capturedImage, location: capturedLocation) { result in
                        switch result {
                        case .success:
                            saveMessage = "Photo saved!"
                        case .failure(let error):
                            saveMessage = "Error saving: \(error.localizedDescription)"
                        }
                        showingSaveAlert = true
                    }
                }
                .padding()
            }
        }
    }

    private var cameraScreen: some View {
        ZStack {
            // Preview, frame mask and overlay share one full-screen coordinate space,
            // which is also the camera view's, so the crop rect maps 1:1
            GeometryReader { geo in
                let frame = captureFrame(in: geo.size)
                ZStack {
                    CameraView(capturedImage: $capturedImage, takePicture: $takePicture, useFrontCamera: $useFrontCamera, isFlashDisabled: $isFlashDisabled, cropRect: frame)

                    if let frame = frame, let image = referenceImage {
                        CaptureFrameMask(frame: frame)

                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: frame.width, height: frame.height)
                            .clipped()
                            .opacity(0.5)
                            .position(x: frame.midX, y: frame.midY)
                            .allowsHitTesting(false)
                    }
                }
            }
            .ignoresSafeArea()

            // Swiping anywhere on the camera screen moves the template carousel
            CarouselDragArea(controller: carousel)
                .ignoresSafeArea()

            // Top controls: discover feed (left), flash toggle (center), account (right)
            VStack {
                HStack {
                    NavigationLink(value: AppRoute.feeds) {
                        TopBarIcon(systemName: "magnifyingglass")
                    }
                    Spacer()
                    Button {
                        isFlashDisabled.toggle()
                    } label: {
                        TopBarIcon(systemName: isFlashDisabled ? "bolt.slash" : "bolt")
                    }
                    Spacer()
                    NavigationLink(value: AppRoute.account) {
                        TopBarIcon(systemName: "person.fill")
                    }
                }
                .padding(.top, 28)
                .padding(.horizontal, 12)
                Spacer()
            }
            .zIndex(2)

            VStack {
                Spacer()

                // Strip and shutter share the same center line, so the selected
                // carousel item sits hidden behind the shutter and they read as one control
                ZStack {
                    TemplateStrip(items: templates, controller: carousel)
                    .frame(height: 60)
                    .frame(maxWidth: .infinity)

                    ShutterButton(action: {
                        capturedLocation = locationProvider.currentLocation
                        takePicture = true
                    }, assetName: selectedTemplate?.assetName)
                }
                .offset(y: -20)
                .padding(.horizontal, 16)

                HStack {
                    // Picks a custom reference photo (old scene / imitation target)
                    Button {
                        isImagePickerPresented = true
                    } label: {
                        BottomBarIcon(systemName: "photo.on.rectangle.angled", highlighted: overlayImage != nil)
                    }

                    Spacer()

                    // Shows the active reference and opens its image series
                    ZStack(alignment: .trailing) {
                        Button(action: openOverlaySeries) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 14)
                                    .fill(Color.black.opacity(0.45))
                                    .frame(height: 48)
                                HStack(spacing: 6) {
                                    Image(systemName: "square.grid.2x2")
                                        .font(.system(size: 13))
                                        .foregroundColor(.white.opacity(0.8))
                                    Text(overlayLabel)
                                        .foregroundColor(.white)
                                        .font(.system(size: 16, weight: .medium))
                                        .lineLimit(1)
                                }
                                // Leave room for the clear button on a custom photo
                                .padding(.leading, 16)
                                .padding(.trailing, overlayImage != nil ? 40 : 16)
                            }
                        }

                        // A picked photo belongs to no series, so it gets its own clear button
                        if overlayImage != nil {
                            Button {
                                overlayImage = nil
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 18))
                                    .foregroundColor(.white.opacity(0.8))
                                    .frame(width: 44, height: 48)
                            }
                        }
                    }
                    .frame(maxWidth: 180)

                    Spacer()

                    Button {
                        useFrontCamera.toggle()
                    } label: {
                        BottomBarIcon(systemName: "arrow.triangle.2.circlepath")
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .sheet(isPresented: $isImagePickerPresented) {
            PhotoPicker(selectedImage: $overlayImage)
        }
        // Track location only while the camera is showing
        .onAppear { locationProvider.start() }
        .onDisappear { locationProvider.stop() }
    }

    static func formatCoordinate(_ location: CLLocation) -> String {
        String(format: "%.5f, %.5f", location.coordinate.latitude, location.coordinate.longitude)
    }
}

// Keeps a copy of the bundled templates in Application Support (not exposed via
// the Files app); TemplateImageCache reads from there before falling back to the bundle.
enum TemplateStorage {
    private static var didPersist = false

    static func persistBundledTemplates() {
        guard !didPersist else { return }
        didPersist = true
        DispatchQueue.global(qos: .utility).async {
            let fm = FileManager.default
            guard let appSupportURL = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return }
            let templatesDir = appSupportURL.appendingPathComponent("ImageSeries/DemoSeries", isDirectory: true)
            do {
                try fm.createDirectory(at: templatesDir, withIntermediateDirectories: true)
            } catch {
                print("[TemplateStorage] Failed to create directory: \(error)")
                return
            }

            for ext in ["jpg", "jpeg", "png", "heic"] {
                for bundleURL in Bundle.main.urls(forResourcesWithExtension: ext, subdirectory: "ImageSeries/DemoSeries") ?? [] {
                    let targetURL = templatesDir.appendingPathComponent(bundleURL.lastPathComponent)
                    do {
                        let bundleData = try Data(contentsOf: bundleURL)
                        if let existing = try? Data(contentsOf: targetURL), existing == bundleData { continue }
                        try bundleData.write(to: targetURL, options: .atomic)
                    } catch {
                        print("[TemplateStorage] Failed to persist \(bundleURL.lastPathComponent): \(error)")
                    }
                }
            }
        }
    }
}

// Saves through the Photos framework rather than UIImageWriteToSavedPhotosAlbum,
// because only an asset creation request can attach a location to the photo
enum PhotoLibrarySaver {
    enum SaveError: LocalizedError {
        case notAuthorized
        case failed

        var errorDescription: String? {
            switch self {
            case .notAuthorized: return "SpotSeeker can't add to your photo library. Allow it in Settings > Privacy > Photos."
            case .failed: return "The photo couldn't be saved."
            }
        }
    }

    static func save(_ image: UIImage, location: CLLocation?, completion: @escaping (Result<Void, Error>) -> Void) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async { completion(.failure(SaveError.notAuthorized)) }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                let request = PHAssetChangeRequest.creationRequestForAsset(from: image)
                request.location = location
            }) { success, error in
                DispatchQueue.main.async {
                    completion(success ? .success(()) : .failure(error ?? SaveError.failed))
                }
            }
        }
    }
}

struct PhotoPicker: UIViewControllerRepresentable {
    @Binding var selectedImage: UIImage?

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: PhotoPicker

        init(_ parent: PhotoPicker) {
            self.parent = parent
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)

            guard let provider = results.first?.itemProvider,
                  provider.canLoadObject(ofClass: UIImage.self) else { return }

            provider.loadObject(ofClass: UIImage.self) { image, _ in
                DispatchQueue.main.async {
                    self.parent.selectedImage = image as? UIImage
                }
            }
        }
    }
}

// Darkens everything outside the capture frame and outlines the frame,
// marking which part of the preview ends up in the saved photo
struct CaptureFrameMask: View {
    let frame: CGRect

    var body: some View {
        GeometryReader { geo in
            Path { path in
                path.addRect(CGRect(origin: .zero, size: geo.size))
                path.addRect(frame)
            }
            .fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))

            Rectangle()
                .stroke(Color.white.opacity(0.7), lineWidth: 1)
                .frame(width: frame.width, height: frame.height)
                .position(x: frame.midX, y: frame.midY)
        }
        .allowsHitTesting(false)
    }
}

struct TopBarIcon: View {
    let systemName: String

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.black.opacity(0.45))
                .frame(width: 44, height: 44)
            Image(systemName: systemName)
                .font(.system(size: 20, weight: .medium))
                .foregroundColor(.white)
        }
    }
}

struct BottomBarIcon: View {
    let systemName: String
    var highlighted: Bool = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .fill(highlighted ? Color.white.opacity(0.35) : Color.black.opacity(0.45))
                .frame(width: 52, height: 52)
            Image(systemName: systemName)
                .font(.system(size: 24, weight: .medium))
                .foregroundColor(.white)
        }
    }
}

struct ShutterButton: View {
    let action: () -> Void
    let assetName: String?

    var body: some View {
        Button(action: action) {
            ZStack {
                if let name = assetName {
                    RasterTemplateView(assetName: name)
                        .scaledToFill()
                        .frame(width: 80, height: 80)
                        .clipShape(Circle())
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.9), lineWidth: 6)
                                .shadow(color: Color.black.opacity(0.4), radius: 6, x: 0, y: 4)
                        )
                        .allowsHitTesting(false)
                } else {
                    Circle()
                        .stroke(Color.white.opacity(0.9), lineWidth: 6)
                        .frame(width: 80, height: 80)
                        .shadow(color: Color.black.opacity(0.4), radius: 6, x: 0, y: 4)
                }
            }
        }
        .accessibilityLabel("Shutter")
    }
}
