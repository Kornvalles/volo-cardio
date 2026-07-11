// Generates the 1024×1024 app icon (Activity-ring style, matching the in-app
// LevelRing / watch activityRing). Regenerate and copy into both targets with:
//
//   swift Tools/GenerateAppIcon.swift AppIcon.png
//   cp AppIcon.png "VO2 Max iOS App/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
//   cp AppIcon.png "VO2 Max Watch App/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
//
// Not part of any build target — a standalone macOS script (needs SwiftUI's
// ImageRenderer, macOS 13+).

import SwiftUI
import ImageIO
import UniformTypeIdentifiers

let ACCENT = Color(red: 0x30 / 255, green: 0xD1 / 255, blue: 0x58 / 255)

/// The app icon: the same Activity-ring style as the in-app ring — a 270° arc
/// open at the bottom, faint track + accent gradient progress with a glow — with
/// "VO₂" centered and given clear space from the stroke.
struct IconView: View {
    let size: CGFloat
    var fraction: Double = 0.66

    var body: some View {
        let lineWidth = size * 0.072
        let sweep = 270.0 / 360.0
        ZStack {
            // Backdrop: near-black vertical gradient with a soft green center glow.
            Rectangle().fill(
                LinearGradient(colors: [Color(white: 0.10), .black],
                               startPoint: .top, endPoint: .bottom))
            Circle()
                .fill(RadialGradient(colors: [ACCENT.opacity(0.16), .clear],
                                     center: .center, startRadius: 0, endRadius: size * 0.40))

            // Ring — inset from the canvas edges for icon margins.
            ZStack {
                Circle()
                    .trim(from: 0, to: sweep)
                    .stroke(Color.white.opacity(0.12),
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(135))
                    .padding(lineWidth / 2)

                Circle()
                    .trim(from: 0, to: sweep * fraction)
                    .stroke(
                        AngularGradient(
                            gradient: Gradient(colors: [ACCENT.opacity(0.7), ACCENT]),
                            center: .center,
                            startAngle: .degrees(0), endAngle: .degrees(270)),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(135))
                    .padding(lineWidth / 2)
                    .shadow(color: ACCENT.opacity(0.5), radius: lineWidth * 0.5)
            }
            .frame(width: size * 0.64, height: size * 0.64)

            // VO₂ — sized to sit well inside the ring's inner diameter.
            (Text("VO").font(.system(size: size * 0.15, weight: .bold))
                + Text("2").font(.system(size: size * 0.10, weight: .bold)).baselineOffset(-size * 0.03))
                .tracking(-size * 0.004)
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
    }
}

@MainActor
func render(to path: String) {
    let renderer = ImageRenderer(content: IconView(size: 1024))
    renderer.scale = 1
    guard let cg = renderer.cgImage else { fatalError("no cgImage") }
    let url = URL(fileURLWithPath: path)
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { fatalError("no dest") }
    CGImageDestinationAddImage(dest, cg, nil)
    CGImageDestinationFinalize(dest)
    print("wrote \(path)")
}

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"
MainActor.assumeIsolated { render(to: out) }
