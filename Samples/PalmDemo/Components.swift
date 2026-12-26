import SwiftUI
import UIKit

extension Color {
    /// A color from a hex value such as 0x0A2A5C, with a separate value for dark mode.
    init(hex light: UInt32, dark: UInt32? = nil) {
        func color(_ hex: UInt32) -> UIColor {
            UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        self.init(UIColor { $0.userInterfaceStyle == .dark ? color(dark ?? light) : color(light) })
    }

    // QazSmartVision.AI brand, as in the Android demo.
    static let brandPrimary = Color(hex: 0x0A2A5C)
    static let brandBright = Color(hex: 0x2F74E0)
    static let brandAccent = Color(hex: 0xA9D0F5)
    static let brand = Color(hex: 0x1F5FC9, dark: 0xADC6FF)
    static let primaryContainer = Color(hex: 0xD8E2FF, dark: 0x00458F)
    static let onPrimaryContainer = Color(hex: 0x001A42, dark: 0xD8E2FF)
    static let screen = Color(hex: 0xF8F9FF, dark: 0x111318)
    static let surface = Color(hex: 0xFFFFFF, dark: 0x1D2024)

    static let live = Color(hex: 0x1B7F3B, dark: 0x6DD58C)
    static let liveContainer = Color(hex: 0xD3F5DC, dark: 0x0F5223)
    static let spoof = Color(hex: 0xBA1A1A, dark: 0xFFB4AB)
    static let spoofContainer = Color(hex: 0xFFDAD6, dark: 0x93000A)
    static let unknown = Color(hex: 0xE39B00)
    static let neutralBar = Color(hex: 0x8A9397)
    static let cameraLive = Color(hex: 0x6DD58C)
}

/// The QazSmartVision mark, drawn from the same vector paths as the Android demo's ic_logo.
struct BrandLogo: View {
    var size: CGFloat = 40

    var body: some View {
        Canvas { context, canvas in
            let s = canvas.width / 40
            context.scaleBy(x: s, y: s)
            let tile = Path(roundedRect: CGRect(x: 0, y: 0, width: 40, height: 40), cornerRadius: 12)
            context.fill(tile, with: .linearGradient(
                Gradient(stops: [.init(color: .brandAccent, location: 0), .init(color: .brandBright, location: 0.5),
                                 .init(color: .brandPrimary, location: 1)]),
                startPoint: CGPoint(x: 6, y: 0), endPoint: CGPoint(x: 34, y: 40)))
            let stroke = StrokeStyle(lineWidth: 3.6, lineCap: .round)
            context.stroke(Path(ellipseIn: CGRect(x: 9.5, y: 9.5, width: 18, height: 18)), with: .color(.white), style: stroke)
            var handle = Path()
            handle.move(to: CGPoint(x: 21.8, y: 21.8))
            handle.addLine(to: CGPoint(x: 29.4, y: 29.4))
            context.stroke(handle, with: .color(.white), style: stroke)
            var sparkle = Path()
            sparkle.move(to: CGPoint(x: 18.5, y: 13.6))
            sparkle.addCurve(to: CGPoint(x: 23.4, y: 18.5), control1: CGPoint(x: 18.95, y: 16.9), control2: CGPoint(x: 20.1, y: 18.05))
            sparkle.addCurve(to: CGPoint(x: 18.5, y: 23.4), control1: CGPoint(x: 20.1, y: 18.95), control2: CGPoint(x: 18.95, y: 20.1))
            sparkle.addCurve(to: CGPoint(x: 13.6, y: 18.5), control1: CGPoint(x: 18.05, y: 20.1), control2: CGPoint(x: 16.9, y: 18.95))
            sparkle.addCurve(to: CGPoint(x: 18.5, y: 13.6), control1: CGPoint(x: 16.9, y: 18.05), control2: CGPoint(x: 18.05, y: 16.9))
            context.fill(sparkle, with: .color(.white))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A rectangle with rounded bottom corners (UnevenRoundedRectangle needs iOS 17).
struct BottomRounded: Shape {
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(UIBezierPath(roundedRect: rect, byRoundingCorners: [.bottomLeft, .bottomRight],
                          cornerRadii: CGSize(width: radius, height: radius)).cgPath)
    }
}

/// A segmented pill on a dark background: the selected option is white.
struct PillPicker<Value: Equatable>: View {
    let options: [(String, Value)]
    let selection: Value
    let select: (Value) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options.indices, id: \.self) { index in
                let selected = options[index].1 == selection
                Button { select(options[index].1) } label: {
                    Text(options[index].0)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selected ? Color.brandPrimary : .white)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 34)
                        .background(selected ? Color.white : Color.clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(.black.opacity(0.25), in: Capsule())
    }
}

struct HomeCard: View {
    let title: String
    let subtitle: String
    let symbol: String
    var tint = Color.onPrimaryContainer
    var container = Color.primaryContainer
    var subtitleColor = Color.secondary
    var chevron = true

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(tint)
                .frame(width: 52, height: 52)
                .background(container, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(Color.primary)
                Text(subtitle).font(.subheadline).foregroundStyle(subtitleColor)
            }
            .multilineTextAlignment(.leading)
            Spacer()
            if chevron { Image(systemName: "chevron.right").foregroundStyle(.tertiary) }
        }
        .padding()
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 16))
    }
}

/// The round picture that stands for a person: their initial on a color. A palm crop would not
/// tell a person who it is, and is biometric data, so none is shown or stored.
struct Avatar: View {
    /// nil for a palm that matches nobody.
    let name: String?
    var size: CGFloat = 56

    private static let colors: [UInt32] = [0x1F5FC9, 0x00796B, 0x2E7D32, 0x8E24AA,
                                           0xC2185B, 0xD84315, 0x5D4037, 0x455A64]

    var body: some View {
        ZStack {
            Circle().fill(color)
            if let name {
                Text(name.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? "?")
                    .font(.system(size: size * 0.46, weight: .bold))
            } else {
                Image(systemName: "hand.raised.fill").font(.system(size: size * 0.42))
            }
        }
        .foregroundStyle(.white)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// A name always gets the same color, the same one as in the Android demo.
    private var color: Color {
        guard let name else { return .neutralBar }
        let hash = name.trimmingCharacters(in: .whitespaces).lowercased().utf16
            .reduce(Int32(0)) { $0 &* 31 &+ Int32($1) }
        let count = Int32(Self.colors.count)
        return Color(hex: Self.colors[Int(((hash % count) + count) % count)])
    }
}
