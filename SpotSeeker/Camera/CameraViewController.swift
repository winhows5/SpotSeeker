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
            self.delegate?.didCaptureImage(image)
        }
    }
}
