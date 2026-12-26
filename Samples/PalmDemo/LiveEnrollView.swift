import QSVPalm
import SwiftUI

/// Enrolls from the live camera without a shutter: takes three templates of the same palm while
/// it is held still, then asks for a name.
final class LiveEnrollCamera: PalmCamera {
    static let samples = 3
    private static let sampleGap: TimeInterval = 0.4

    struct Scan {
        let templates: [Data]
        /// Who is already enrolled with this palm, if anyone.
        let similar: String?
        let suggestedName: String
        let store: PalmStore
    }

    @Published var scan: Scan?

    // Used only on analysisQueue.
    private var gate = PalmGate(zone: PalmGate.enrollment)
    private var templates: [Data] = []
    private var lastSample = Date.distantPast
    /// True while the name dialog is open; frames are skipped.
    private var holding = false

    func scanAgain() {
        analysisQueue.async {
            self.templates = []
            self.gate.reset()
            self.holding = false
        }
    }

    override func process(_ frame: PalmImage, sdk: PalmSdk) throws {
        if holding { return }
        let (palm, detectMs) = try milliseconds { try sdk.detect(frame) }
        var extractMs: Int?
        var message = gate.check(palm, width: frame.width, height: frame.height)
        // A short pause between samples so they are not the same instant.
        if message == nil, let palm, Date().timeIntervalSince(lastSample) >= Self.sampleGap {
            // A blurred scan would be stored and weaken every later match.
            if try !sdk.isSharp(frame, palm) {
                message = "Image is blurry. Hold still"
            } else {
                let (template, ms) = try milliseconds { try sdk.extractTemplate(frame, palm) }
                extractMs = ms
                if let first = templates.first, PalmSdk.verify(first, template) <= PalmSdk.matchThreshold {
                    message = "Keep showing the same palm"
                } else {
                    templates.append(template)
                    lastSample = Date()
                }
            }
        }
        let count = templates.count
        var found: Scan?
        if count == Self.samples {
            holding = true
            let store = DemoEngine.shared.store()
            let similar = store.search(templates[0], maxResults: 1).first
                .flatMap { $0.score > PalmSdk.matchThreshold ? $0.person.name : nil }
            found = Scan(templates: templates, similar: similar,
                         suggestedName: similar ?? Names.random(excluding: store.people.map(\.name)), store: store)
        }
        let progress = "\(count)/\(Self.samples)"
        let text = message.map { count > 0 ? "\($0)  \(progress)" : $0 } ?? "\(PalmGate.still)  \(progress)"
        let overlay = overlay(palm, frame, color: message == nil ? .cameraLive : .brandAccent)
        let timing = timingText(detect: detectMs, extract: extractMs)
        DispatchQueue.main.async {
            self.overlay = overlay
            self.timing = timing
            self.hint = text
            if let found { self.scan = found }
        }
    }
}

struct LiveEnrollView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var camera = LiveEnrollCamera()
    @State private var name = ""
    @State private var asking = false

    var body: some View {
        CameraScreen(camera: camera, title: "Enroll palm", top: { EmptyView() }, bottom: { EmptyView() })
            .onReceive(camera.$scan) { scan in
                guard let scan else { return }
                name = scan.suggestedName
                asking = true
            }
            .alert("Name", isPresented: $asking, presenting: camera.scan) { scan in
                TextField("Name", text: $name)
                Button("Enroll") { save(scan) }
                Button("Scan again") {
                    camera.scan = nil
                    camera.scanAgain()
                }
                Button("Cancel", role: .cancel) { dismiss() }
            } message: { scan in
                if let similar = scan.similar {
                    Text("This palm looks like \(similar). Saving under the same name adds these scans to them.")
                }
            }
    }

    private func save(_ scan: LiveEnrollCamera.Scan) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let person = try scan.store.enroll(name: clean.isEmpty ? scan.suggestedName : clean,
                                               templates: scan.templates)
            model.show("\(person.name) enrolled")
        } catch {
            model.show("Something went wrong: \(error.localizedDescription)")
        }
        dismiss()
    }
}
