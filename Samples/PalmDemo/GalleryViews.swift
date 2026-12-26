import CoreGraphics
import QSVPalm
import SwiftUI

/// The template of one photo, or the message explaining why there is none.
enum PalmAnalysis {
    case template(Data)
    case problem(String)

    /// Call off the main thread. Enrolling also rejects cut-off and blurred palms.
    static func run(_ photo: CGImage, sdk: PalmSdk, enrolling: Bool = false) throws -> PalmAnalysis {
        let image = try PalmImage(photo)
        guard let palm = try sdk.detect(image) else { return .problem("No palm was found in this photo.") }
        guard palm.isUsable else {
            return .problem("Show the inner side of the hand, flat and facing the camera.")
        }
        if enrolling, PalmGate.isCut(palm.bounds, width: image.width, height: image.height) {
            return .problem("Part of the palm is cut off. Use a photo with the whole palm inside it.")
        }
        if enrolling, try !sdk.isSharp(image, palm) {
            return .problem("This photo is too blurry to enroll. Use a sharper one.")
        }
        return .template(try sdk.extractTemplate(image, palm))
    }
}

private struct PhotoView: View {
    let photo: CGImage

    var body: some View {
        Image(decorative: photo, scale: 1).resizable().scaledToFit()
            .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

/// Progress, or an error with a way back.
private struct Waiting: View {
    let error: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            if let error {
                Image(systemName: "exclamationmark.triangle").font(.largeTitle).foregroundStyle(Color.spoof)
                Text(error).multilineTextAlignment(.center)
                Button("Choose another photo") { dismiss() }.buttonStyle(.borderedProminent)
            } else {
                ProgressView()
                Text("Analyzing palm…").foregroundStyle(.secondary)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Analyzes a photo and enrolls its palm under a name.
struct EnrollView: View {
    let photo: CGImage

    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var template: Data?
    @State private var error: String?
    @State private var name = ""
    @State private var hint: String?
    @State private var names: [String] = []
    @State private var saving = false

    var body: some View {
        Group {
            if template != nil {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        PhotoView(photo: photo).frame(maxWidth: .infinity, maxHeight: 340)
                        if let hint { Text(hint).font(.subheadline).foregroundStyle(Color.brand) }
                        HStack {
                            TextField("Name", text: $name).textFieldStyle(.roundedBorder)
                            if !names.isEmpty {
                                Menu {
                                    ForEach(names, id: \.self) { existing in Button(existing) { name = existing } }
                                } label: { Image(systemName: "chevron.down.circle") }
                                .accessibilityLabel("Enrolled names")
                            }
                        }
                        Button(action: enroll) { Text("Enroll").frame(maxWidth: .infinity) }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                            .disabled(saving || name.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    .padding()
                }
            } else {
                Waiting(error: error)
            }
        }
        .background(Color.screen)
        .navigationTitle("Enroll palm")
        .navigationBarTitleDisplayMode(.inline)
        .task { await analyze() }
    }

    private func analyze() async {
        guard template == nil, error == nil else { return }
        let photo = self.photo
        do {
            let (result, store, sdk) = try await offMain { () -> (PalmAnalysis, PalmStore, PalmSdk) in
                let sdk = try DemoEngine.shared.sdk()
                return (try PalmAnalysis.run(photo, sdk: sdk, enrolling: true), DemoEngine.shared.store(), sdk)
            }
            switch result {
            case .problem(let message): error = message
            case .template(let found):
                names = store.people.map(\.name)
                if let best = store.search(found, maxResults: 1).first, best.score > PalmSdk.matchThreshold {
                    // Probably someone already enrolled: suggest adding this photo to them.
                    name = best.person.name
                    hint = String(format: "This looks like %@ (score %.2f). Saving under the same name adds this photo to them.",
                                  best.person.name, best.score)
                } else {
                    name = Names.random(excluding: names)
                }
                template = found
            }
        } catch {
            self.error = "Something went wrong: \(error.localizedDescription)"
        }
    }

    private func enroll() {
        guard let template, !saving else { return }
        saving = true
        let store = DemoEngine.shared.store()
        do {
            let existed = store.find(name: name) != nil
            let person = try store.enroll(name: name, templates: [template])
            model.show(existed ? "Added photo \(person.photoCount) for \(person.name)" : "\(person.name) enrolled")
            dismiss()
        } catch {
            saving = false
            model.show("Something went wrong: \(error.localizedDescription)")
        }
    }
}

/// Analyzes a photo and identifies its palm against the enrolled people (1:N).
struct IdentifyView: View {
    private struct Result {
        let candidates: [Match]
        let enrolled: Int
        let milliseconds: Double
        let threshold: Float
    }

    let photo: CGImage

    @Environment(\.dismiss) private var dismiss
    @State private var result: Result?
    @State private var error: String?

    var body: some View {
        Group {
            if let result {
                content(result)
            } else {
                Waiting(error: error)
            }
        }
        .background(Color.screen)
        .navigationTitle("Identify palm")
        .navigationBarTitleDisplayMode(.inline)
        .task { await identify() }
    }

    private func content(_ result: Result) -> some View {
        let best = result.candidates.first.flatMap { $0.score > result.threshold ? $0 : nil }
        return ScrollView {
            VStack(spacing: 16) {
                HStack(spacing: 16) {
                    VStack {
                        PhotoView(photo: photo).frame(width: 140, height: 140)
                        Text("Photo").font(.caption).foregroundStyle(.secondary)
                    }
                    VStack {
                        Avatar(name: best?.person.name, size: 120).frame(width: 140, height: 140)
                        Text("Best match").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Text(result.enrolled == 0 ? "No one is enrolled yet" : best?.person.name ?? "Unknown person")
                    .font(.title2.bold())
                    .foregroundStyle(best != nil ? Color.live : Color.primary)
                Text(result.enrolled == 0 ? "Enroll a palm first, then identify."
                     : best.map { String(format: "Match score %.2f (threshold %.2f)", $0.score, result.threshold) }
                        ?? String(format: "No enrolled person scored above %.2f.", result.threshold))
                    .font(.subheadline).foregroundStyle(.secondary)
                if result.enrolled > 0 { candidates(result) }
                Button { dismiss() } label: { Text("Done").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
            .padding()
        }
    }

    private func candidates(_ result: Result) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Top matches · \(result.enrolled == 1 ? "1 person" : "\(result.enrolled) people") searched in "
                 + String(format: "%.1f ms", result.milliseconds))
                .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(result.candidates, id: \.person.id) { candidate in
                HStack(spacing: 12) {
                    Avatar(name: candidate.person.name, size: 40)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(candidate.person.name)
                            Spacer()
                            Text(String(format: "%.2f", candidate.score)).monospacedDigit()
                        }
                        ProgressView(value: Double(min(1, max(0, candidate.score))))
                            .tint(candidate.score > result.threshold ? .live : .neutralBar)
                    }
                }
            }
        }
        .padding()
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 16))
    }

    private func identify() async {
        guard result == nil, error == nil else { return }
        let photo = self.photo
        do {
            let (analysis, found) = try await offMain { () -> (PalmAnalysis, Result?) in
                let sdk = try DemoEngine.shared.sdk()
                let analysis = try PalmAnalysis.run(photo, sdk: sdk)
                guard case .template(let template) = analysis else { return (analysis, nil) }
                let store = DemoEngine.shared.store()
                let start = DispatchTime.now()
                let candidates = store.search(template, maxResults: Config.topMatches)
                let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1e6
                return (analysis, Result(candidates: candidates, enrolled: store.count,
                                         milliseconds: elapsed, threshold: PalmSdk.matchThreshold))
            }
            if case .problem(let message) = analysis { error = message }
            result = found
        } catch {
            self.error = "Something went wrong: \(error.localizedDescription)"
        }
    }
}
