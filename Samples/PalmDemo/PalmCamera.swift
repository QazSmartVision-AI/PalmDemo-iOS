import AVFoundation
import CoreImage
import QSVPalm
import SwiftUI

/// Runs the camera and hands upright frames to the subclass, one at a time.
class PalmCamera: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    struct Overlay {
        var box: CGRect?
        var color = Color.brandAccent
        var label: String?
        var imageSize = CGSize(width: 720, height: 1280)
        var mirrored = false
    }

    let session = AVCaptureSession()
    @Published var overlay = Overlay()
    @Published var hint: String? = "Show your open palm"
    @Published var timing = ""
    @Published var failure: String?

    private let sessionQueue = DispatchQueue(label: "PalmCamera.session")
    let analysisQueue = DispatchQueue(label: "PalmCamera.analysis")
    private let output = AVCaptureVideoDataOutput()
    private let context = CIContext()
    private var useFront = false  // session queue
    private var mirrored = false  // analysis queue

    /// The frame drawn on screen, if any.
    var guide: CGRect? { PalmGate.enrollment.guide }

    /// Called on analysisQueue for every frame. Override.
    func process(_ frame: PalmImage, sdk: PalmSdk) throws {}

    func start() {
        AVCaptureDevice.requestAccess(for: .video) { granted in
            guard granted else {
                self.fail("Camera permission is needed. Allow it in Settings.")
                return
            }
            self.sessionQueue.async {
                guard !self.session.isRunning else { return }
                self.configure()
                self.session.startRunning()
            }
        }
    }

    func stop() {
        sessionQueue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    func switchCamera() {
        overlay.box = nil
        sessionQueue.async {
            self.useFront.toggle()
            self.configure()
        }
    }

    /// Runs on sessionQueue.
    private func configure() {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.inputs.forEach { session.removeInput($0) }

        let position: AVCaptureDevice.Position = useFront ? .front : .back
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
                ?? AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
            fail("The camera is not available.")
            return
        }
        session.addInput(input)
        session.sessionPreset = session.canSetSessionPreset(.hd1280x720) ? .hd1280x720 : .vga640x480
        if !session.outputs.contains(output) {
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: analysisQueue)
            guard session.canAddOutput(output) else {
                fail("The camera is not available.")
                return
            }
            session.addOutput(output)
        }
        // Upright and unmirrored, as the SDK expects. The preview mirrors the front camera,
        // so the box is mirrored when drawn.
        if let connection = output.connection(with: .video) {
            if connection.isVideoOrientationSupported { connection.videoOrientation = .portrait }
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = false
            }
        }
        let front = device.position == .front
        analysisQueue.async { self.mirrored = front }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        autoreleasepool {
            guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
            let image = CIImage(cvPixelBuffer: buffer)
            guard let frame = context.createCGImage(image, from: image.extent) else { return }
            do {
                let sdk = try DemoEngine.shared.sdk()
                try process(try PalmImage(frame), sdk: sdk)
            } catch let error as PalmError where error.code != .invalidArgument && error.code != .failed {
                fail(error.localizedDescription)  // a license problem cannot be recovered from
            } catch {
                print("Frame analysis failed: \(error)")
            }
        }
    }

    /// The overlay for a frame's palm. Call on analysisQueue.
    func overlay(_ palm: Palm?, _ frame: PalmImage, color: Color, label: String? = nil) -> Overlay {
        Overlay(box: palm?.bounds, color: color, label: label,
                imageSize: CGSize(width: frame.width, height: frame.height), mirrored: mirrored)
    }

    /// How long the last frame took; nil means the template was not extracted.
    func timingText(detect: Int, extract: Int?) -> String {
        "Detect \(detect) ms · Extract \(extract.map { "\($0) ms" } ?? "-")"
    }

    private func fail(_ message: String) {
        DispatchQueue.main.async { self.failure = message }
    }
}

func milliseconds<T>(_ work: () throws -> T) rethrows -> (T, Int) {
    let start = DispatchTime.now()
    let result = try work()
    return (result, Int((DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000))
}

/// Decides when a live frame is good enough to use: a usable palm, large enough, inside the frame
/// and held still. Use from one thread.
struct PalmGate {
    static let still = "Hold still…"
    /// Where a live palm must be. The preview cuts off the frame's sides on tall phones.
    struct Zone {
        /// The frame the whole palm has to be in, as parts of the image; nil for anywhere in it.
        let guide: CGRect?
        /// How far the palm's middle may be from the image's, as a part of its width or height.
        /// Used with a guide.
        let maxOffCenter: CGFloat
        /// How far the palm may move between frames and still count as held still.
        let maxShift: CGFloat
        /// Smallest palm, as a part of the image's short side.
        let minSpan: CGFloat
    }

    /// Strict: an enrolled scan is used for every later match.
    static let enrollment = Zone(guide: CGRect(x: 0.09, y: 0.15, width: 0.82, height: 0.70),
                                 maxOffCenter: 0.10, maxShift: 0.07, minSpan: 0.5)
    /// Loose, so that identifying stays quick: the palm only has to be whole in the image.
    static let identification = Zone(guide: nil, maxOffCenter: 0, maxShift: 0.12, minSpan: 0.4)

    let zone: Zone
    private static let stillFrames = 2
    private var center = CGPoint.zero
    private var count = 0


    /// Whether the palm reaches the edge of the image, so part of it is probably missing.
    static func isCut(_ box: CGRect, width: Int, height: Int) -> Bool {
        let margin = 0.01 * CGFloat(min(width, height))
        return box.minX < margin || box.minY < margin
            || box.maxX > CGFloat(width) - margin || box.maxY > CGFloat(height) - margin
    }

    /// The hint to show, or nil when this frame can be used: the whole palm must be inside the
    /// guide frame, near its middle.
    mutating func check(_ palm: Palm?, width: Int, height: Int) -> String? {
        guard let palm, palm.isUsable else {
            count = 0
            return palm == nil ? "Show your open palm" : "Turn your palm toward the camera"
        }
        let box = palm.bounds
        let side = CGFloat(min(width, height))
        if max(box.width, box.height) < zone.minSpan * side {
            count = 0
            return "Move your palm closer"
        }
        if let part = zone.guide {
            let guide = part.applying(CGAffineTransform(scaleX: CGFloat(width), y: CGFloat(height)))
            if box.width > guide.width || box.height > guide.height {
                count = 0
                return "Move your palm farther away"
            }
            if !guide.contains(box)
                || abs(box.midX - CGFloat(width) / 2) > zone.maxOffCenter * CGFloat(width)
                || abs(box.midY - CGFloat(height) / 2) > zone.maxOffCenter * CGFloat(height) {
                count = 0
                return "Put your whole palm in the center of the frame"
            }
        } else if box.minX < 1 || box.minY < 1
            || box.maxX > CGFloat(width) - 1 || box.maxY > CGFloat(height) - 1 {
            // At or past the edge.
            count = 0
            return "Keep your whole palm in view"
        }
        let moved = hypot(box.midX - center.x, box.midY - center.y)
        count = count > 0 && moved < zone.maxShift * side ? count + 1 : 1
        center = CGPoint(x: box.midX, y: box.midY)
        return count < Self.stillFrames ? Self.still : nil
    }

    mutating func reset() { count = 0 }
}

/// The live camera image.
private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {}
}

/// Full-screen camera with the palm box, the timing, and the screen's own controls.
struct CameraScreen<Top: View, Bottom: View>: View {
    @ObservedObject var camera: PalmCamera
    let title: String
    @ViewBuilder let top: Top
    @ViewBuilder let bottom: Bottom
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            CameraPreview(session: camera.session).ignoresSafeArea()
            GeometryReader { geometry in
                if let guide = camera.guide { guideFrame(guide, in: geometry.size) }
                if camera.overlay.box != nil { box(in: geometry.size) }
            }
            .ignoresSafeArea()

            VStack(spacing: 8) {
                HStack {
                    Button { dismiss() } label: { circleIcon("xmark") }.accessibilityLabel("Close")
                    Spacer()
                    Text(title).font(.headline).foregroundStyle(.white).shadow(radius: 3)
                    Spacer()
                    Button { camera.switchCamera() } label: { circleIcon("arrow.triangle.2.circlepath.camera") }
                        .accessibilityLabel("Switch camera")
                }
                if !camera.timing.isEmpty {
                    Text(camera.timing)
                        .font(.caption.monospacedDigit()).foregroundStyle(.white).multilineTextAlignment(.center)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
                }
                top
                Spacer()
                if let hint = camera.hint {
                    Text(hint)
                        .font(.headline).foregroundStyle(.white).multilineTextAlignment(.center)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(.black.opacity(0.6), in: Capsule())
                        .padding(.bottom, 24)
                } else {
                    bottom
                }
            }
            .padding()

            if let failure = camera.failure {
                VStack(spacing: 16) {
                    Text(failure).foregroundStyle(.white).multilineTextAlignment(.center)
                    Button("Close") { dismiss() }.buttonStyle(.borderedProminent)
                }
                .padding()
                .background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 16))
                .padding()
            }
        }
        .onAppear { camera.start() }
        .onDisappear { camera.stop() }
    }

    private func circleIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.headline).foregroundStyle(.white)
            .frame(width: 44, height: 44)
            .background(.black.opacity(0.5), in: Circle())
    }

    private func guideFrame(_ guide: CGRect, in size: CGSize) -> some View {
        let image = camera.overlay.imageSize
        let scale = max(size.width / image.width, size.height / image.height)
        let width = guide.width * image.width * scale
        let height = guide.height * image.height * scale
        return RoundedRectangle(cornerRadius: 24)
            .stroke(.white.opacity(0.7), style: StrokeStyle(lineWidth: 2, dash: [10, 8]))
            .frame(width: width, height: height)
            .position(x: size.width / 2, y: size.height / 2)
    }

    /// Maps the box from image pixels to the aspect-filled, possibly mirrored preview.
    @ViewBuilder private func box(in size: CGSize) -> some View {
        let overlay = camera.overlay
        if let box = overlay.box {
            let image = overlay.imageSize
            let scale = max(size.width / image.width, size.height / image.height)
            let dx = (size.width - image.width * scale) / 2
            let dy = (size.height - image.height * scale) / 2
            let x = overlay.mirrored ? image.width - box.maxX : box.minX
            let rect = CGRect(x: x * scale + dx, y: box.minY * scale + dy,
                              width: box.width * scale, height: box.height * scale)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 12)
                    .stroke(overlay.color, lineWidth: 3)
                    .frame(width: rect.width, height: rect.height)
                if let label = overlay.label {
                    Text(label)
                        .font(.subheadline.bold()).foregroundStyle(.white)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(overlay.color, in: Capsule())
                        .offset(y: -36)
                }
            }
            .position(x: rect.midX, y: rect.midY)
        }
    }
}
