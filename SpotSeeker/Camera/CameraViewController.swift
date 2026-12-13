//
//  CameraViewController.swift
//  SpotSeeker
//
//  Created by ByteDance on 7/5/25.
//

import UIKit
import AVFoundation

protocol CameraViewControllerDelegate: AnyObject {
    func didCaptureImage(_ image: UIImage)
}

class CameraViewController: UIViewController, AVCapturePhotoCaptureDelegate {
    // Optional: there is no session on the simulator or when camera access is denied
    private var captureSession: AVCaptureSession?
    private var photoOutput: AVCapturePhotoOutput?
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private let sessionQueue = DispatchQueue(label: "SpotSeeker.camera.session")
    weak var delegate: CameraViewControllerDelegate?
    private var currentPosition: AVCaptureDevice.Position = .back
    var isFlashDisabled: Bool = true
    // Capture frame in view coordinates; nil saves the full sensor image
    var cropRect: CGRect?
    // Frame and view size snapshotted at shutter press, used once the photo arrives
    private var pendingCrop: (rect: CGRect, viewSize: CGSize)?

    override func viewDidLoad() {
        super.viewDidLoad()
        setupCamera(position: currentPosition)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        startRunning()
    }

    // Stop the camera while another page (feed, profile, album) is pushed on top
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        guard let session = captureSession else { return }
        sessionQueue.async {
            if session.isRunning { session.stopRunning() }
        }
    }

    private func setupCamera(position: AVCaptureDevice.Position) {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position) else {
            print("[Camera] No camera available")
            return
        }
        let session = AVCaptureSession()
        session.sessionPreset = .photo
        let output = AVCapturePhotoOutput()

        do {
            let input = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(input), session.canAddOutput(output) else { return }
            session.addInput(input)
            session.addOutput(output)
        } catch {
            print("[Camera] Failed to set up camera input: \(error)")
            return
        }

        captureSession = session
        photoOutput = output

        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.connection?.videoOrientation = .portrait
        layer.frame = view.bounds
        view.layer.addSublayer(layer)
        previewLayer = layer

        startRunning()
    }

    private func startRunning() {
        guard let session = captureSession else { return }
        sessionQueue.async {
            if !session.isRunning { session.startRunning() }
        }
    }

    func setCameraPosition(_ position: AVCaptureDevice.Position) {
        guard position != currentPosition else { return }
        currentPosition = position
        // Before viewDidLoad there is no session yet; setupCamera will use currentPosition
        guard let session = captureSession,
              let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position) else { return }
        do {
            let newInput = try AVCaptureDeviceInput(device: device)
            session.beginConfiguration()
            for input in session.inputs { session.removeInput(input) }
            if session.canAddInput(newInput) { session.addInput(newInput) }
            session.commitConfiguration()
        } catch {
            print("[Camera] Failed to switch camera: \(error)")
        }
    }

    func capturePhoto() {
        guard let output = photoOutput else { return }
        pendingCrop = cropRect.map { ($0, view.bounds.size) }
        let settings = AVCapturePhotoSettings()
        if !isFlashDisabled && output.supportedFlashModes.contains(.auto) {
            settings.flashMode = .auto
        } else {
            settings.flashMode = .off
        }
        output.capturePhoto(with: settings, delegate: self)
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard let imageData = photo.fileDataRepresentation(), let image = UIImage(data: imageData) else {
            return
        }
        DispatchQueue.main.async {
            let crop = self.pendingCrop
            self.pendingCrop = nil
            DispatchQueue.global(qos: .userInitiated).async {
                let result = crop.map { Self.cropped(image, toViewRect: $0.rect, viewSize: $0.viewSize) } ?? image
                DispatchQueue.main.async {
                    self.delegate?.didCaptureImage(result)
                }
            }
        }
    }

    // Maps a rect drawn over the preview back onto the full photo. The preview layer
    // shows the same 4:3 image aspect-filled into the view, so the inverse of that
    // scale-and-center transform gives the matching region of the photo.
    static func cropped(_ image: UIImage, toViewRect rect: CGRect, viewSize: CGSize) -> UIImage {
        let imageSize = image.size
        guard viewSize.width > 0, viewSize.height > 0, imageSize.width > 0, imageSize.height > 0 else { return image }
        let scale = max(viewSize.width / imageSize.width, viewSize.height / imageSize.height)
        let offsetX = (viewSize.width - imageSize.width * scale) / 2
        let offsetY = (viewSize.height - imageSize.height * scale) / 2
        let cropRect = CGRect(
            x: (rect.minX - offsetX) / scale,
            y: (rect.minY - offsetY) / scale,
            width: rect.width / scale,
            height: rect.height / scale
        )
        .intersection(CGRect(origin: .zero, size: imageSize))
        .integral
        guard !cropRect.isEmpty else { return image }

        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        format.opaque = true
        return UIGraphicsImageRenderer(size: cropRect.size, format: format).image { _ in
            image.draw(at: CGPoint(x: -cropRect.minX, y: -cropRect.minY))
        }
    }
}
