//
//  ContentView.swift
//  SpotSeeker
//
//  Created by Wenhao.Wang on 7/5/25.
//

import SwiftUI
import PhotosUI
import UIKit

struct ContentView: View {
    @State private var capturedImage: UIImage?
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

    // Reference image to line the shot up against: a picked photo wins over the template
    @ViewBuilder
    private var referenceOverlay: some View {
        if let overlayImage = overlayImage {
            Image(uiImage: overlayImage)
                .resizable()
                .scaledToFit()
                .opacity(0.5)
        } else if let item = selectedTemplate {
            RasterOverlayView(assetName: item.assetName)
                .opacity(0.5)
        }
    }

    var body: some View {
        NavigationStack {
            if let capturedImage = capturedImage {
                reviewScreen(capturedImage)
            } else {
                cameraScreen
            }
        }
        .alert("Save Status", isPresented: $showingSaveAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveMessage)
        }
        .onAppear {
            TemplateStorage.persistBundledTemplates()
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

            HStack {
                Button("Take Another Photo") {
                    self.capturedImage = nil
                }
                .padding()

                Button("Save Photo") {
                    ImageSaver().save(image: capturedImage) { result in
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
            CameraView(capturedImage: $capturedImage, takePicture: $takePicture, useFrontCamera: $useFrontCamera, isFlashDisabled: $isFlashDisabled)
                .ignoresSafeArea()

            referenceOverlay

            // Top controls: discover feed (left), flash toggle (center), profile (right)
            VStack {
                HStack {
                    NavigationLink(destination: FeedsView()) {
                        TopBarIcon(systemName: "magnifyingglass")
                    }
                    Spacer()
                    Button {
                        isFlashDisabled.toggle()
                    } label: {
                        TopBarIcon(systemName: isFlashDisabled ? "bolt.slash" : "bolt")
                    }
                    Spacer()
                    NavigationLink(destination: ProfileView()) {
                        TopBarIcon(systemName: "gearshape")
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
                    TemplateStrip(items: templates, selectedId: selectedTemplateId) { item in
                        selectedTemplateId = item.id
                        overlayImage = nil
                    }
                    .frame(height: 60)
                    .frame(maxWidth: .infinity)

                    ShutterButton(action: { takePicture = true }, assetName: selectedTemplate?.assetName)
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

                    NavigationLink(destination: ImageSeriesView()) {
                        BottomBarIcon(systemName: "square.grid.2x2")
                    }
                    .padding(.leading, 8)

                    Spacer()

                    // Shows the active reference; tapping clears a custom photo
                    Button {
                        overlayImage = nil
                    } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 14)
                                .fill(Color.black.opacity(0.45))
                                .frame(height: 44)
                            HStack(spacing: 6) {
                                Text(overlayLabel)
                                    .foregroundColor(.white)
                                    .font(.system(size: 16, weight: .medium))
                                if overlayImage != nil {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(.white.opacity(0.8))
                                        .font(.system(size: 14))
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }
                    .frame(maxWidth: .infinity)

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

class ImageSaver: NSObject {
    private var completionHandler: ((Result<Void, Error>) -> Void)?

    func save(image: UIImage, completionHandler: @escaping (Result<Void, Error>) -> Void) {
        self.completionHandler = completionHandler
        UIImageWriteToSavedPhotosAlbum(image, self, #selector(saveCompleted), nil)
    }

    @objc func saveCompleted(_ image: UIImage, didFinishSavingWithError error: Error?, contextInfo: UnsafeRawPointer) {
        if let error = error {
            completionHandler?(.failure(error))
        } else {
            completionHandler?(.success(()))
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
            RoundedRectangle(cornerRadius: 6)
                .fill(highlighted ? Color.white.opacity(0.35) : Color.black.opacity(0.45))
                .frame(width: 36, height: 36)
            Image(systemName: systemName)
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
