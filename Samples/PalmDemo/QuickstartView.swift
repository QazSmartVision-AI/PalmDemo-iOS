import SwiftUI

/// How to add the Palm SDK, detect, compare, store templates and fix usual problems.
struct QuickstartView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Detect and compare palms on the device, in a photo or a camera frame.")
                    .foregroundStyle(.secondary)
                step(1, "Add the SDK",
                     text: "Add the PalmSDK-iOS folder to your Xcode project as a local package and link QSVPalm. The models are inside the package.\nSet your license in the app (Config.swift in the demo). The SDK checks it when the engine is created, for this app's bundle identifier.")
                step(2, "Create the engine", text: "Create one QsvPalm, reuse it, and call it off the main thread.",
                     code: """
                     import QSVPalm

                     let sdk = try QsvPalm(license: licenseText)
                     """)
                step(3, "Detect a palm",
                     text: "detect returns the palm, or nil when there is none. Pass an upright, unmirrored image.",
                     code: """
                     let image = try PalmImage(cgImage)
                     guard let palm = try sdk.detect(image),
                           palm.isUsable else { return }
                     // Too blurred to enroll:
                     guard try sdk.sharpness(image, palm: palm) >= 0.4
                     else { return }
                     """)
                step(4, "Extract a template and compare",
                     text: "A template is the palm's features. Compare two for a 1:1 verification.",
                     code: """
                     let template = try sdk.extractTemplate(image, palm: palm)
                     let score = PalmTemplate.verify(enrolled, template)
                     // same palm when score > 0.71
                     """)
                step(5, "Store a template",
                     text: "Save a template as 512 bytes and read it back later. Templates never leave the device.",
                     code: """
                     let saved: Data = template.data
                     let restored = try PalmTemplate(data: saved)
                     """)
                step(6, "Thresholds",
                     text: "• Match (0.71): two templates of the same palm score above this.\n• Left and right hands are different palms. Enroll them under different names.")
                step(7, "Troubleshooting",
                     text: "• License error (PalmError): the license is invalid, is for another bundle identifier, or has expired. The message says which.\n• No palm found: show the open palm to the camera, larger and well lit.\n• The simulator has no camera; use a device for real palms.")
            }
            .padding(20)
        }
        .background(Color.screen)
        .navigationTitle("Quickstart")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func step(_ number: Int, _ title: String, text: String, code: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text("\(number)").font(.subheadline.bold()).foregroundStyle(.white)
                    .frame(width: 28, height: 28).background(Color.brandPrimary, in: Circle())
                Text(title).font(.headline)
            }
            Text(text).font(.subheadline)
            if let code {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(code).font(.system(size: 13, design: .monospaced)).padding(12)
                }
                .background(Color.screen, in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 16))
    }
}
