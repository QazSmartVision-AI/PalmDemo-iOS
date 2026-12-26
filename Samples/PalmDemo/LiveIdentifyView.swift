import QSVPalm
import SwiftUI

/// Identifies from the live camera (1:N). "Real-time" keeps analyzing and updating the result;
/// "Stop on match" (the default) stops once an enrolled person is identified.
final class LiveIdentifyCamera: PalmCamera {
    struct Panel {
        let name: String?
        let title: String
        let detail: String
    }

    struct Found: Identifiable {
        let id = UUID()
        let name: String
        let score: Float
        let threshold: Float
    }

    private static let stopKey = "stopOnMatch"

    @Published var panel: Panel?
    @Published var match: Found?
    @Published private(set) var stopOnMatch = UserDefaults.standard.object(forKey: stopKey) as? Bool ?? true

    // Used only on analysisQueue.
    private var gate = PalmGate(zone: PalmGate.identification)
    private var analyzeStop = true
    private var holding = false
    /// Bumped by resume, so a result from before it is not shown after it. Main thread writes.
    private let generationLock = NSLock()
    private var generation = 0

    private var currentGeneration: Int {
        generationLock.lock()
        defer { generationLock.unlock() }
        return generation
    }

    override var guide: CGRect? { nil }

    override init() {
        super.init()
        let stop = stopOnMatch
        analysisQueue.async { self.analyzeStop = stop }
    }

    func setStopOnMatch(_ stop: Bool) {
        stopOnMatch = stop
        UserDefaults.standard.set(stop, forKey: Self.stopKey)
        analysisQueue.async { self.analyzeStop = stop }
    }

    /// Clears the shown result and starts analyzing again.
    func resume() {
        generationLock.lock()
        generation += 1
        generationLock.unlock()
        overlay.box = nil
        panel = nil
        hint = "Show your open palm"
        analysisQueue.async {
            self.gate.reset()
            self.holding = false
        }
    }

    override func process(_ frame: PalmImage, sdk: PalmSdk) throws {
        if holding { return }
        let frameGeneration = currentGeneration
        let (palm, detectMs) = try milliseconds { try sdk.detect(frame) }
        if let message = gate.check(palm, width: frame.width, height: frame.height) {
            let overlay = overlay(palm, frame, color: .brandAccent)
            let timing = timingText(detect: detectMs, extract: nil)
            publish(frameGeneration) {
                self.overlay = overlay
                self.timing = timing
                // While the palm settles, keep the last result on screen.
                if message != PalmGate.still || self.panel == nil {
                    self.panel = nil
                    self.hint = message
                }
            }
            return
        }
        let (template, extractMs) = try milliseconds { try sdk.extractTemplate(frame, palm!) }
        let store = DemoEngine.shared.store()
        let threshold = PalmSdk.matchThreshold
        let best = store.search(template, maxResults: 1).first
        let person = best.flatMap { $0.score > threshold ? $0.person : nil }
        let score = best?.score ?? 0
        let enrolled = store.count
        let panel = Panel(
            name: person?.name,
            title: person?.name ?? (enrolled == 0 ? "No one is enrolled yet" : "Unknown person"),
            detail: person != nil ? String(format: "Match score %.2f (threshold %.2f)", score, threshold)
                : enrolled == 0 ? "Enroll a palm first, then identify."
                : String(format: "Closest score %.2f (threshold %.2f)", score, threshold))
        let overlay = overlay(palm, frame, color: person != nil ? .cameraLive : .unknown,
                              label: person?.name ?? "Unknown person")
        let timing = timingText(detect: detectMs, extract: extractMs)
        var found: Found?
        if analyzeStop, let person {
            holding = true
            found = Found(name: person.name, score: score, threshold: threshold)
        }
        publish(frameGeneration) {
            self.overlay = overlay
            self.timing = timing
            self.hint = nil
            self.panel = panel
            if let found { self.match = found }
        }
    }

    private func publish(_ frameGeneration: Int, _ update: @escaping () -> Void) {
        DispatchQueue.main.async {
            if frameGeneration == self.currentGeneration { update() }
        }
    }
}

struct LiveIdentifyView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var camera = LiveIdentifyCamera()
    /// "Done" on the match screen: close the camera too, once that screen is gone.
    @State private var closeAfterMatch = false

    var body: some View {
        CameraScreen(camera: camera, title: "Identify palm") {
            PillPicker(options: [("Real-time", false), ("Stop on match", true)], selection: camera.stopOnMatch) {
                camera.setStopOnMatch($0)
            }
        } bottom: {
            if let panel = camera.panel {
                HStack(spacing: 12) {
                    Avatar(name: panel.name)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(panel.title).font(.headline)
                            .foregroundStyle(panel.name != nil ? Color.cameraLive : .white)
                        Text(panel.detail).font(.subheadline).foregroundStyle(.white.opacity(0.8))
                    }
                    Spacer()
                }
                .padding()
                .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 20))
            }
        }
        // Presenting the match screen stops the camera, and onAppear isn't reliably called again
        // when it closes, so restart and resume here.
        .fullScreenCover(item: $camera.match, onDismiss: {
            if closeAfterMatch {
                dismiss()
            } else {
                camera.start()
                camera.resume()
            }
        }) { match in
            LiveMatchView(match: match) { done in
                closeAfterMatch = done
                camera.match = nil
            }
        }
    }
}

/// The "Stop on match" result. "Scan again" returns to the camera; "Done" closes it too.
struct LiveMatchView: View {
    let match: LiveIdentifyCamera.Found
    let close: (_ done: Bool) -> Void

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Button { close(false) } label: {
                    Image(systemName: "chevron.left").font(.headline).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Back")
                Spacer()
                Text("Person identified").font(.headline)
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            Spacer()
            Avatar(name: match.name, size: 160)
            Image(systemName: "checkmark.circle.fill").font(.system(size: 44)).foregroundStyle(Color.live)
            Text(match.name).font(.largeTitle.bold())
            Text(String(format: "Match score %.2f (threshold %.2f)", match.score, match.threshold))
                .foregroundStyle(.secondary)
            Spacer()
            Button { close(true) } label: { Text("Done").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent)
            Button { close(false) } label: { Text("Scan again").frame(maxWidth: .infinity) }
                .buttonStyle(.bordered)
        }
        .controlSize(.large)
        .padding()
        .background(Color.screen)
    }
}
