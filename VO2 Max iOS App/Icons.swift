import SwiftUI

/// Line icons traced 1:1 from the Volo design's SVGs (a 24×24 space), scaled to
/// a requested point size. Used where the design's marks are distinctive enough
/// that the SF Symbol set would only approximate them — the glass tab bar and
/// the Home navigation rows. Plain chevrons, hearts, and arrows stay as SF
/// Symbols elsewhere.

struct HomeIcon: View {
    var size: CGFloat
    var color: Color

    var body: some View {
        let s = size / 24
        Path { p in
            p.move(to: CGPoint(x: 4 * s, y: 11 * s))
            p.addLine(to: CGPoint(x: 12 * s, y: 4 * s))
            p.addLine(to: CGPoint(x: 20 * s, y: 11 * s))
            p.move(to: CGPoint(x: 6.5 * s, y: 9.2 * s))
            p.addLine(to: CGPoint(x: 6.5 * s, y: 20 * s))
            p.addLine(to: CGPoint(x: 17.5 * s, y: 20 * s))
            p.addLine(to: CGPoint(x: 17.5 * s, y: 9.2 * s))
        }
        .stroke(color, style: StrokeStyle(lineWidth: 1.8 * s, lineCap: .round, lineJoin: .round))
        .frame(width: size, height: size)
    }
}

/// Three left-aligned lines growing toward the top — the "levels / scale" mark.
struct LevelsIcon: View {
    var size: CGFloat
    var color: Color

    var body: some View {
        let s = size / 24
        Path { p in
            p.move(to: CGPoint(x: 5 * s, y: 18 * s)); p.addLine(to: CGPoint(x: 10 * s, y: 18 * s))
            p.move(to: CGPoint(x: 5 * s, y: 12 * s)); p.addLine(to: CGPoint(x: 14 * s, y: 12 * s))
            p.move(to: CGPoint(x: 5 * s, y: 6 * s));  p.addLine(to: CGPoint(x: 19 * s, y: 6 * s))
        }
        .stroke(color, style: StrokeStyle(lineWidth: 1.9 * s, lineCap: .round))
        .frame(width: size, height: size)
    }
}

/// A rising line with a dot at its peak — the "trend" mark.
struct TrendsIcon: View {
    var size: CGFloat
    var color: Color

    var body: some View {
        let s = size / 24
        ZStack {
            Path { p in
                p.move(to: CGPoint(x: 3 * s, y: 16 * s))
                p.addLine(to: CGPoint(x: 8 * s, y: 11 * s))
                p.addLine(to: CGPoint(x: 12 * s, y: 14 * s))
                p.addLine(to: CGPoint(x: 20 * s, y: 6 * s))
            }
            .stroke(color, style: StrokeStyle(lineWidth: 1.9 * s, lineCap: .round, lineJoin: .round))
            Circle().fill(color)
                .frame(width: 3.4 * s, height: 3.4 * s)
                .position(x: 20 * s, y: 6 * s)
        }
        .frame(width: size, height: size)
    }
}

/// A head-and-shoulders person mark.
struct PersonIcon: View {
    var size: CGFloat
    var color: Color
    var lineWidth: CGFloat = 1.8

    var body: some View {
        let s = size / 24
        ZStack {
            Circle()
                .stroke(color, lineWidth: lineWidth * s)
                .frame(width: 6.8 * s, height: 6.8 * s) // r = 3.4
                .position(x: 12 * s, y: 8 * s)
            Path { p in
                p.move(to: CGPoint(x: 5 * s, y: 20 * s))
                p.addCurve(to: CGPoint(x: 12 * s, y: 14 * s),
                           control1: CGPoint(x: 5 * s, y: 16.3 * s),
                           control2: CGPoint(x: 8.1 * s, y: 14 * s))
                p.addCurve(to: CGPoint(x: 19 * s, y: 20 * s),
                           control1: CGPoint(x: 15.9 * s, y: 14 * s),
                           control2: CGPoint(x: 19 * s, y: 16.3 * s))
            }
            .stroke(color, style: StrokeStyle(lineWidth: lineWidth * s, lineCap: .round, lineJoin: .round))
        }
        .frame(width: size, height: size)
    }
}

/// The Volo logo mark: a dark rounded tile with an inset accent ring, echoing
/// the app's five-segment gauge (conic accent sweeping most of the circle).
struct VoloMark: View {
    var size: CGFloat = 24

    var body: some View {
        let s = size / 24
        RoundedRectangle(cornerRadius: 7 * s, style: .continuous)
            .fill(RadialGradient(
                colors: [Color(red: 22 / 255, green: 33 / 255, blue: 26 / 255),
                         Color(red: 5 / 255, green: 16 / 255, blue: 11 / 255)],
                center: UnitPoint(x: 0.3, y: 0.2), startRadius: 0, endRadius: size))
            .overlay(
                Circle()
                    .inset(by: 6.25 * s)
                    .stroke(
                        AngularGradient(
                            gradient: Gradient(stops: [
                                .init(color: Theme.accent, location: 0.0),
                                .init(color: Theme.accent, location: 0.511),
                                .init(color: Theme.white(0.10), location: 0.512),
                                .init(color: Theme.white(0.10), location: 0.75),
                                .init(color: .clear, location: 0.751),
                                .init(color: .clear, location: 1.0),
                            ]),
                            center: .center, angle: .degrees(135)),
                        lineWidth: 2.5 * s)
            )
            .frame(width: size, height: size)
    }
}
