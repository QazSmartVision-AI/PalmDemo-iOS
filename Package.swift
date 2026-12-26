// swift-tools-version: 5.9
import PackageDescription

// Palm SDK for iOS, as a prebuilt binary framework.
let package = Package(
    name: "QSVPalm",
    platforms: [.iOS(.v16)],
    products: [
        .library(name: "QSVPalm", targets: ["QSVPalm"]),
    ],
    targets: [
        .binaryTarget(name: "QSVPalm", path: "Frameworks/QSVPalm.xcframework"),
    ]
)
