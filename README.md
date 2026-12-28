<div align="center">

<img src="https://github.com/user-attachments/assets/68c41b0f-2298-420b-b847-31165faaa502" alt="QazSmartVision.AI" width="480">

# Palm SDK — iOS samples

**Palm detection and palm recognition for iOS.**<br>
Everything runs on the device, with no network connection.

![iOS 16+](https://img.shields.io/badge/iOS-16%2B-000000?logo=apple&logoColor=white)
![Arch](https://img.shields.io/badge/arch-arm64%20%7C%20x86__64%20(simulator)-blue)
![On-device](https://img.shields.io/badge/runs-100%25%20on--device-success)

[Screenshots and video](#sample-app-screenshots-and-video) · [Sample app](#sample-app) · [Build and run](#build-and-run) · [Using the SDK](#using-the-sdk-in-your-app) · [Licenses](#licenses)

</div>

## Sample app screenshots and video

<p align="center">
  <a href="https://pub-61ba5c5d7d794c4bbe52260a9e3aec89.r2.dev/palm-sdk/phone-demo.mp4"><img src="https://github.com/user-attachments/assets/fe3457bd-76e6-4989-a06f-10ed3e4cf421" width="280" alt="Palm Demo enrolling a palm and identifying it with the live camera"></a><br>
  <em>Recorded on an iPhone. <a href="https://pub-61ba5c5d7d794c4bbe52260a9e3aec89.r2.dev/palm-sdk/phone-demo.mp4">Watch the full video</a>.</em>
</p>

<p align="center">
  <a href="https://github.com/user-attachments/assets/79f4c765-9e09-49e2-beef-a8818319edcb"><img src="https://github.com/user-attachments/assets/79f4c765-9e09-49e2-beef-a8818319edcb" width="24%" alt="Palm Demo home screen with enroll, identify, enrolled palms and Quickstart options"></a>
  <a href="https://github.com/user-attachments/assets/74a17a93-7dfc-4c7c-bde0-12e4554f7174"><img src="https://github.com/user-attachments/assets/74a17a93-7dfc-4c7c-bde0-12e4554f7174" width="24%" alt="Enrolling a palm from the live camera, with the palm outlined in the frame"></a>
  <a href="https://github.com/user-attachments/assets/37bf2b6a-9cd1-47a5-9a75-0536285664dc"><img src="https://github.com/user-attachments/assets/37bf2b6a-9cd1-47a5-9a75-0536285664dc" width="24%" alt="Live camera identifying an enrolled palm with a match score of 0.86"></a>
  <a href="https://github.com/user-attachments/assets/7c96e9cc-be2a-4f9b-b5bc-7a8fc932465b"><img src="https://github.com/user-attachments/assets/7c96e9cc-be2a-4f9b-b5bc-7a8fc932465b" width="24%" alt="Photo identified as an enrolled person with a match score of 0.92"></a><br>
  <em>Home, live enrollment, live identification, and identification from a photo.</em>
</p>

## Sample app

This repository contains the prebuilt SDK framework (`Frameworks/`) and the sample app in one
Xcode project (`Samples/Samples.xcodeproj`).

```text
PalmDemo-iOS/
├── Samples/                          Palm Demo sample, with the in-app Quickstart (SwiftUI)
│   └── Samples.xcodeproj
├── Frameworks/                       the prebuilt SDK
│   └── QSVPalm.xcframework           Palm SDK
└── Package.swift                     Swift Package Manager manifest for the framework
```

- **Palm Demo:** enroll palms from the photo library or the live camera, identify from a photo or
  the live camera, and browse or delete enrolled palms.

The live camera has two modes. **Stop on match** (the default) stops as soon as an enrolled person
is recognized. **Real-time** keeps identifying. When enrolling, the app asks for the whole palm in
the center of the frame and rejects cut-off or blurred scans.

## Requirements

- Xcode (the frameworks were built with Xcode 27; older versions have not been tested)
- An iPhone or iPad with iOS 16 or later

The framework runs on devices (arm64) and in the iOS Simulator (arm64 and x86_64). The sample app runs on both, but the
live camera needs a device.

## Build and run

1. Clone the repository and open `Samples/Samples.xcodeproj` in Xcode.
2. Select the `PalmDemo` target and choose your development team under **Signing & Capabilities**.
3. Run the `PalmDemo` scheme on your device.

The included license covers the bundle identifier `ai.qazsmartvision.palmdemo`. A bundle
identifier can belong to only one Apple team, so if Xcode cannot register it for yours, use your
own identifier and [request a license](#licenses) for it.

## Using the SDK in your app

1. Drag the XCFramework into your app target and choose **Embed & Sign**. It needs no other
   libraries. You can also add it with Swift Package Manager: this repository's `Package.swift`
   provides the `QSVPalm` library.

2. Create one SDK object and reuse it. Creating it checks the license and loads the models, so
   create it and call the analysis methods off the main thread.

   ```swift
   import QSVPalm

   let sdk = try QsvPalm(license: license)               // throws PalmError

   let image = try PalmImage(uiImage)                    // applies the photo's orientation
   if let palm = try sdk.detect(image), palm.isUsable {
       let sharpness = try sdk.sharpness(image, palm: palm)     // the sample requires 0.4 to enroll
       let template = try sdk.extractTemplate(image, palm: palm)
       let score = PalmTemplate.verify(template, enrolledTemplate)
       let samePalm = score > 0.71
   }

   sdk.close()                                           // when you no longer need it
   ```

- **Images.** `PalmImage(uiImage)` applies the photo's orientation. `PalmImage(cgImage)` expects an
  upright, unmirrored image, at most 4096 pixels on a side.
- **Storing templates.** Save `template.data` and load it with `PalmTemplate(data:)`.

## Licenses

The SDK needs a license to run. Pass it as a string that starts with `QSVL1.`. A license covers
the bundle identifiers it names. The sample app includes a development
license (`Config.swift`), valid through December 31, 2027, which does not unlock your own app.

### Get a license

**Free 30-day trial (self-service).** Sign up at the [License Portal](https://lic.qazsmartvision.com/)
with your company name and work email. The sign-in code arrives by email. Then:

1. Choose **Palm SDK** and **iOS**.
2. Enter your bundle identifier, for example `com.yourcompany.yourapp`. You can enter several,
   one per line or separated by commas, or a prefix ending in `.*` to cover every identifier
   under it.
3. Click **Generate trial license**. The key appears in a dialog. Copy it, and it stays under
   **License history**. Download the `.txt` file if you prefer.

iOS bundle identifiers use letters, digits, hyphens and dots, and must not contain underscores.
Use the identifier that is set in your Xcode target.

**Perpetual license (paid).** For a license with no expiry date, or for longer terms, email
[info@qazsmartvision.com](mailto:info@qazsmartvision.com) with your company, the platforms you need,
and your application IDs. Our team issues the license after payment.

If the license check fails, creating the SDK throws a `PalmError`, and its `code` tells you why:

| `PalmError.code` | Cause |
| --- | --- |
| `.licenseInvalid` | The license is missing or malformed, is for another platform, or doesn't include Palm. |
| `.licenseAppMismatch` | The license doesn't cover this app's bundle identifier. |
| `.licenseExpired` | The license has expired. |

The framework includes ncnn and OpenMP, whose licenses are inside it.

## Support

Questions about the SDK, licenses or the sample: [info@qazsmartvision.com](mailto:info@qazsmartvision.com).
