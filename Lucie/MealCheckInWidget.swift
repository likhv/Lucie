import SwiftUI
import AVFoundation

/// The meal check-in state of the input bar: a live camera card with a shutter.
/// Rendered inside the composer's glass, inset slightly so the glass forms a rim.
struct MealCheckInWidget: View {
    var onClose: () -> Void
    /// Receives the captured photo's encoded data (HEIC/JPEG).
    var onCapture: (Data) -> Void = { _ in }

    @State private var camera = CameraController()
    @State private var shutterCount = 0
    /// Drives the entrance: the card settles in, then the controls follow.
    @State private var isRevealed = false

    var body: some View {
        cameraLayer
            .aspectRatio(3 / 4, contentMode: .fit)
            // Concentric with the bar: its radius minus the 4pt rim below.
            .clipShape(.rect(cornerRadius: Composer.widgetCornerRadius - 4))
            .widgetReveal(isRevealed, step: 0)
            .overlay(alignment: .topLeading) {
                WidgetCircleButton(.ellipsis, title: "More Options") {
                    // Flash, switch camera, pick from library, etc.
                }
                .hapticTap()
                .padding(12)
                .widgetReveal(isRevealed, step: 1)
            }
            .overlay(alignment: .topTrailing) {
                WidgetCircleButton(.x, title: "Close Meal Check-in", action: onClose)
                    .padding(12)
                    .widgetReveal(isRevealed, step: 1)
            }
            .overlay(alignment: .bottom) {
                shutterButton
                    .padding(.bottom, 16)
                    .widgetReveal(isRevealed, step: 2)
            }
            .padding(4)
            .sensoryFeedback(.impact(weight: .medium), trigger: shutterCount)
            // Same entrance as the other widgets (see `WidgetLayout`).
            .onAppear { isRevealed = false }
            .task { isRevealed = true }
            .task { await camera.start() }
            .onDisappear { camera.stop() }
    }

    @ViewBuilder
    private var cameraLayer: some View {
        switch camera.status {
        case .running:
            CameraPreview(session: camera.session)
                .transition(.opacity)
        case .idle:
            Color.black
        case .denied, .unavailable:
            ZStack {
                Color.black
                Text(camera.status == .denied
                     ? "Allow camera access in Settings to check in a meal."
                     : "Camera unavailable")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(32)
            }
        }
    }

    private var shutterButton: some View {
        Button {
            shutterCount += 1
            Task {
                if let data = await camera.capturePhoto() {
                    onCapture(data)
                }
            }
        } label: {
            ZStack {
                Circle()
                    .fill(.black.opacity(0.55))
                Circle()
                    .strokeBorder(.white.opacity(0.75), lineWidth: 3)
                Circle()
                    .fill(.white)
                    .padding(8)
            }
            .frame(width: 76, height: 76)
        }
        .buttonStyle(ShutterButtonStyle())
        .disabled(camera.status != .running)
        .accessibilityLabel("Take Photo")
    }
}

/// Shrinks the shutter slightly while pressed.
private struct ShutterButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.bouncy(duration: 0.25), value: configuration.isPressed)
    }
}

// MARK: - Camera

/// Owns the capture session for the back camera and takes photos.
@Observable
final class CameraController {
    enum Status { case idle, running, denied, unavailable }

    private(set) var status: Status = .idle
    @ObservationIgnored let session = AVCaptureSession()
    @ObservationIgnored private let photoOutput = AVCapturePhotoOutput()
    @ObservationIgnored private var isConfigured = false
    /// Kept alive until the in-flight capture finishes.
    @ObservationIgnored private var photoDelegate: PhotoCaptureDelegate?

    func start() async {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            break
        case .notDetermined:
            guard await AVCaptureDevice.requestAccess(for: .video) else {
                status = .denied
                return
            }
        default:
            status = .denied
            return
        }

        if !isConfigured {
            guard configure() else {
                status = .unavailable
                return
            }
            isConfigured = true
        }

        // `startRunning()` blocks, so keep it off the main thread.
        let session = self.session
        await Task.detached { session.startRunning() }.value
        withAnimation(.easeOut(duration: 0.25)) { status = .running }
    }

    func stop() {
        let session = self.session
        Task.detached { session.stopRunning() }
    }

    func capturePhoto() async -> Data? {
        guard status == .running else { return nil }
        return await withCheckedContinuation { continuation in
            let delegate = PhotoCaptureDelegate { data in
                continuation.resume(returning: data)
            }
            photoDelegate = delegate
            photoOutput.capturePhoto(with: AVCapturePhotoSettings(), delegate: delegate)
        }
    }

    private func configure() -> Bool {
        guard
            let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
            let input = try? AVCaptureDeviceInput(device: device)
        else { return false }

        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .photo
        guard session.canAddInput(input), session.canAddOutput(photoOutput) else { return false }
        session.addInput(input)
        session.addOutput(photoOutput)
        return true
    }
}

/// Bridges AVFoundation's delegate callback to a closure.
private nonisolated final class PhotoCaptureDelegate: NSObject, AVCapturePhotoCaptureDelegate {
    private let completion: @Sendable (Data?) -> Void

    init(completion: @escaping @Sendable (Data?) -> Void) {
        self.completion = completion
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        completion(error == nil ? photo.fileDataRepresentation() : nil)
    }
}

/// Shows the live camera feed, filling its frame.
private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.backgroundColor = .black
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        // Safe: `layerClass` guarantees the backing layer's type.
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}

#Preview {
    MealCheckInWidget(onClose: {})
        .glassEffect(.regular, in: .rect(cornerRadius: Composer.widgetCornerRadius))
        .padding(.horizontal, 24)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .preferredColorScheme(.dark)
}
