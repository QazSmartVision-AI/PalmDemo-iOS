import PhotosUI
import SwiftUI
import UIKit

@main
struct PalmDemoApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            HomeView().environmentObject(model)
        }
    }
}

/// A gallery photo chosen for enrolling or identifying.
final class Photo: Hashable {
    let image: CGImage
    init(_ image: CGImage) { self.image = image }
    static func == (lhs: Photo, rhs: Photo) -> Bool { lhs === rhs }
    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

enum Route: Hashable {
    case enroll(Photo), identify(Photo), enrolled, quickstart
}

/// App-wide state shown on the home screen.
@MainActor
final class AppModel: ObservableObject {
    enum LicenseState {
        case checking, active, failed(String)
    }

    @Published var license = LicenseState.checking
    @Published var enrolledCount = 0
    @Published var path: [Route] = []
    @Published var toast: String?

    var isActive: Bool {
        if case .active = license { return true }
        return false
    }

    /// Creates the SDK (checking the license and loading the models) and counts the enrolled
    /// palms, off the main thread.
    func refresh() async {
        let count = (try? await offMain { DemoEngine.shared.store().count }) ?? 0
        let state: LicenseState
        do {
            _ = try await offMain { try DemoEngine.shared.sdk() }
            state = .active
        } catch {
            state = .failed(error.localizedDescription)
        }
        enrolledCount = count
        license = state
    }

    func show(_ message: String) {
        toast = message
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if toast == message { toast = nil }
        }
    }
}

/// Home: Enroll, Identify, the list of enrolled palms, the quickstart and the license status.
struct HomeView: View {
    private enum Action { case enroll, identify }
    private enum Live: Identifiable {
        case enroll, identify
        var id: Self { self }
    }

    @EnvironmentObject private var model: AppModel
    @State private var pending = Action.enroll
    @State private var showGallery = false
    @State private var galleryItem: PhotosPickerItem?
    @State private var live: Live?
    @State private var showLicense = false

    private var hasCamera: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    var body: some View {
        NavigationStack(path: $model.path) {
            GeometryReader { geometry in
                ScrollView {
                    header(topInset: geometry.safeAreaInsets.top,
                           tall: geometry.size.height + geometry.safeAreaInsets.top
                               + geometry.safeAreaInsets.bottom >= 720)
                    VStack(spacing: 12) {
                        sourceMenu("Enroll palm", "From a photo or the camera", symbol: "person.badge.plus",
                                   action: .enroll, live: .enroll)
                        sourceMenu("Identify palm", "Live camera or a photo", symbol: "hand.raised",
                                   action: .identify, live: .identify)
                        NavigationLink(value: Route.enrolled) {
                            HomeCard(title: "Enrolled palms",
                                     subtitle: model.enrolledCount == 1 ? "1 person" : "\(model.enrolledCount) people",
                                     symbol: "person.3")
                        }
                        .buttonStyle(.plain)
                        NavigationLink(value: Route.quickstart) {
                            HomeCard(title: "Quickstart", subtitle: "Add the SDK, read a first result",
                                     symbol: "book")
                        }
                        .buttonStyle(.plain)
                        Button { showLicense = true } label: { licenseCard }
                            .buttonStyle(.plain)
                    }
                    .padding(20)
                }
                .background(Color.screen)
                .ignoresSafeArea(.container, edges: .top)
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .enroll(let photo): EnrollView(photo: photo.image)
                case .identify(let photo): IdentifyView(photo: photo.image)
                case .enrolled: EnrolledView()
                case .quickstart: QuickstartView()
                }
            }
        }
        .overlay(alignment: .bottom) { toast }
        .task { await model.refresh() }
        .onChange(of: model.path) { path in
            if path.isEmpty { Task { await model.refresh() } }
        }
        .photosPicker(isPresented: $showGallery, selection: $galleryItem, matching: .images)
        .onChange(of: galleryItem) { item in
            guard let item else { return }
            galleryItem = nil
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = ImageTools.decode(data, maxEdge: Config.maxImageEdge) {
                    let photo = Photo(image)
                    model.path.append(pending == .enroll ? .enroll(photo) : .identify(photo))
                } else {
                    model.show("The photo could not be opened.")
                }
            }
        }
        .fullScreenCover(item: $live, onDismiss: { Task { await model.refresh() } }) { screen in
            switch screen {
            case .enroll: LiveEnrollView().environmentObject(model)
            case .identify: LiveIdentifyView()
            }
        }
        .alert("Palm SDK license", isPresented: $showLicense) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(licenseDetails)
        }
    }

    private var licenseDetails: String {
        let app = "This app: \(Bundle.main.bundleIdentifier ?? "")"
        switch model.license {
        case .checking: return "Status: Checking…\n\(app)"
        case .active: return "Status: Activated\n\(app)"
        case .failed(let message): return "Status: Not activated\n\(message)\n\(app)"
        }
    }

    private func sourceMenu(_ title: String, _ subtitle: String, symbol: String,
                            action: Action, live screen: Live) -> some View {
        Menu {
            Button { live = screen } label: { Label("Live camera", systemImage: "video") }
                .disabled(!hasCamera)
            Button {
                pending = action
                showGallery = true
            } label: { Label("Choose from gallery", systemImage: "photo.on.rectangle") }
        } label: {
            HomeCard(title: title, subtitle: subtitle, symbol: symbol)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .disabled(!model.isActive)
        .opacity(model.isActive ? 1 : 0.5)
    }

    /// Brand header with the SDK switch, sized as in the Android demo.
    private func header(topInset: CGFloat, tall: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                BrandLogo(size: 40)
                Text("QazSmartVision.AI").font(.system(size: 18, weight: .bold))
            }
            Text("Palm Demo")
                .font(.system(size: tall ? 36 : 28, weight: .bold))
                .padding(.top, tall ? 16 : 18)
            Text("On-device palm recognition")
                .font(.system(size: tall ? 16 : 14))
                .opacity(0.9)
                .padding(.top, 6)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.top, topInset + (tall ? 18 : 16))
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            ZStack(alignment: .topTrailing) {
                LinearGradient(colors: [.brandPrimary, .brandBright], startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().stroke(.white.opacity(0.08), lineWidth: 26)
                    .frame(width: 220, height: 220)
                    .offset(x: 70, y: topInset - 40)
                Circle().fill(.white.opacity(0.06))
                    .frame(width: 120, height: 120)
                    .offset(x: 30, y: topInset + 80)
            }
            .clipShape(BottomRounded(radius: 24)))
    }

    private var licenseCard: some View {
        let (symbol, color, container, text): (String, Color, Color, String) = {
            switch model.license {
            case .checking: return ("hourglass", .secondary, .primaryContainer, "Checking…")
            case .active: return ("checkmark.shield.fill", .live, .liveContainer, "Activated")
            case .failed(let message): return ("xmark.shield.fill", .spoof, .spoofContainer, "Not activated · \(message)")
            }
        }()
        return HomeCard(title: "License", subtitle: text, symbol: symbol, tint: color, container: container,
                        subtitleColor: color, chevron: false)
    }

    @ViewBuilder private var toast: some View {
        if let message = model.toast {
            Text(message)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.black.opacity(0.8), in: Capsule())
                .padding(.bottom, 24)
                .onTapGesture { model.toast = nil }
        }
    }
}
