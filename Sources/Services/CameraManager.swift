import AVFoundation
import SwiftUI

/// Supports external USB-C UVC dashcams / rear cameras on iPadOS 17+ (plus built-in fallback).
final class CameraManager: ObservableObject {
    @Published var activeDeviceName: String = "لا توجد كاميرا متصلة"
    @Published var isRunning = false
    let session = AVCaptureSession()
    private var configured = false

    func start() {
        guard !configured else {
            if !session.isRunning {
                DispatchQueue.global(qos: .userInitiated).async { self.session.startRunning() }
            }
            return
        }
        configured = true
        let types: [AVCaptureDevice.DeviceType] = [.external, .builtInWideAngleCamera]
        let discovery = AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: .unspecified)
        let device = discovery.devices.first(where: { $0.deviceType == .external }) ?? discovery.devices.first
        guard let cam = device, let input = try? AVCaptureDeviceInput(device: cam) else { return }

        session.beginConfiguration()
        session.sessionPreset = .hd1280x720
        if session.canAddInput(input) { session.addInput(input) }
        session.commitConfiguration()

        DispatchQueue.main.async { self.activeDeviceName = cam.localizedName }
        DispatchQueue.global(qos: .userInitiated).async {
            self.session.startRunning()
            DispatchQueue.main.async { self.isRunning = true }
        }
    }

    func stop() {
        if session.isRunning {
            DispatchQueue.global(qos: .userInitiated).async { self.session.stopRunning() }
            isRunning = false
        }
    }
}

struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewUIView {
        let v = PreviewUIView()
        v.previewLayer.session = session
        v.previewLayer.videoGravity = .resizeAspectFill
        return v
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {}

    final class PreviewUIView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}
