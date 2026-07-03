import SwiftUI

/// The four destinations of the iPhone app.
enum AppTab { case home, levels, trends, profile }

/// The floating, glassy bottom tab bar from the design — a blurred translucent
/// capsule with a light inner rim, four icon-and-label items, and the active
/// item tinted in the accent color.
struct GlassTabBar: View {
    let tab: AppTab
    let showLabels: Bool
    let select: (AppTab) -> Void

    var body: some View {
        HStack(spacing: 4) {
            item(.home, "Home")
            item(.levels, "Levels")
            item(.trends, "Trends")
            item(.profile, "Profile")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background {
            ZStack {
                Capsule().fill(.ultraThinMaterial)
                Capsule().fill(Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255).opacity(0.35))
                Capsule().strokeBorder(Theme.white(0.14), lineWidth: 0.5)
            }
        }
        .clipShape(Capsule())
        .shadow(color: .black.opacity(0.45), radius: 15, x: 0, y: 8)
    }

    @ViewBuilder
    private func item(_ t: AppTab, _ label: String) -> some View {
        let color = t == tab ? Theme.accent : Theme.label(0.5)
        Button { select(t) } label: {
            VStack(spacing: 3) {
                icon(t, color: color)
                if showLabels {
                    Text(label)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(color)
                }
            }
            .frame(width: 66)
            .padding(.top, 8)
            .padding(.bottom, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func icon(_ t: AppTab, color: Color) -> some View {
        switch t {
        case .home:    HomeIcon(size: 25, color: color)
        case .levels:  LevelsIcon(size: 25, color: color)
        case .trends:  TrendsIcon(size: 25, color: color)
        case .profile: PersonIcon(size: 25, color: color)
        }
    }
}

/// The pill button shown on Levels / Trends when they were pushed from Home,
/// returning to the Home tab.
struct BackToHomeButton: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 14, weight: .semibold))
                Text("Home")
                    .font(.system(size: 15, weight: .semibold))
            }
            .foregroundStyle(Theme.accent)
            .padding(.leading, 11)
            .padding(.trailing, 15)
            .padding(.vertical, 8)
            .background(Theme.white(0.08), in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.white(0.1), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
