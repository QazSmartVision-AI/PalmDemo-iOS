import Foundation
import QSVPalm

/// The Palm SDK behind the calls the demo makes. Templates are the SDK's serialized bytes.
final class PalmSdk {
    /// Scores above this are the same palm.
    static let matchThreshold: Float = 0.71
    static let templateSize = PalmTemplate.size
    /// Enrollment rejects palms blurrier than this.
    static let minSharpness: Float = 0.4

    static func verify(_ a: Data, _ b: Data) -> Float {
        guard let first = try? PalmTemplate(data: a), let second = try? PalmTemplate(data: b) else { return 0 }
        return PalmTemplate.verify(first, second)
    }

    private let sdk: QsvPalm

    /// Checks the license and loads the models.
    init() throws {
        sdk = try QsvPalm(license: Config.license)
    }

    func detect(_ image: PalmImage) throws -> Palm? {
        try sdk.detect(image)
    }

    func extractTemplate(_ image: PalmImage, _ palm: Palm) throws -> Data {
        try sdk.extractTemplate(image, palm: palm).data
    }

    /// False for a palm too blurred to enroll.
    func isSharp(_ image: PalmImage, _ palm: Palm) throws -> Bool {
        try sdk.sharpness(image, palm: palm) >= Self.minSharpness
    }
}

/// Owns the SDK instance and the enrolled-palm store. Thread safe.
final class DemoEngine: @unchecked Sendable {
    static let shared = DemoEngine()

    private let lock = NSLock()
    private var loaded: PalmSdk?
    private var opened: PalmStore?

    /// Loads the models on first use. Call off the main thread.
    func sdk() throws -> PalmSdk {
        lock.lock()
        defer { lock.unlock() }
        if let loaded { return loaded }
        let sdk = try PalmSdk()
        loaded = sdk
        return sdk
    }

    func store() -> PalmStore {
        lock.lock()
        defer { lock.unlock() }
        if let opened { return opened }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let store = PalmStore(directory: base.appendingPathComponent("palms"))
        opened = store
        return store
    }
}
