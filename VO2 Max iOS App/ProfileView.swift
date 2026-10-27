import SwiftUI

/// "Profile" — the demographics Volo uses for the level calculation. Shows the
/// effective profile, a custom-profile override (age + biological sex), the raw
/// values read from Apple Health, and the most recent VO₂ Max readings.
struct ProfileView: View {
    /// Set when the permission request came back denied, so the footnote can
    /// point at iOS Settings instead of silently leaving the toggle off.
    @State private var notificationsDenied = false
    @EnvironmentObject var health: HealthKitManager
    @EnvironmentObject var profile: ProfileStore
    @Environment(\.openURL) private var openURL
    /// When hosted in a `NavigationStack` (iOS 26 native tab path), the "Profile"
    /// nav title supplies the heading, so the in-content title is omitted; the
    /// subtitle stays for context.
    var inNavStack: Bool = false

    private var effSex: Biosex { profile.effectiveSex(healthSex: health.biologicalSex) }
    private var effAge: Int { profile.effectiveAge(healthAge: health.age) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header

                summaryCard
                    .padding(.bottom, 22)

                sectionLabel("Level calculation")
                customProfileCard
                    .padding(.bottom, 8)
                footnote("By default your age and sex come from the Health app. Turn this on to set them manually for the level calculation.")
                    .padding(.bottom, 26)

                sectionLabel("Read from Apple Health")
                healthCard
                    .padding(.bottom, 8)
                healthAppLink
                    .padding(.bottom, 8)
                footnote("Volo reads these values only — it never writes to Health, and nothing leaves your device.")
                    .padding(.bottom, 26)

                sectionLabel("Recent readings")
                recentCard
                    .padding(.bottom, 26)

                sectionLabel("Notifications")
                notificationsCard
                    .padding(.bottom, 8)
                footnote(notificationsFootnote)
                    .padding(.bottom, 26)

                sectionLabel("Experimental")
                experimentalCard
                    .padding(.bottom, 8)
                footnote("Save each generated Trends insight so it loads instantly instead of asking the on-device model again, and add a button to request a fresh take. Experimental — behavior may change.")
            }
            .padding(.horizontal, 22)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: - Header + summary

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !inNavStack {
                Text("Profile")
                    .font(.volo(28, weight: .bold))
                    .tracking(28 * -0.02)
                    .foregroundStyle(.white)
            }
            Text("The data Volo uses for your level")
                .font(.volo(15))
                .foregroundStyle(Theme.label(0.55))
        }
        .padding(.bottom, 24)
    }

    private var summaryCard: some View {
        HStack(spacing: 14) {
            PersonIcon(size: 26, color: Theme.accent, lineWidth: 1.7)
                .frame(width: 52, height: 52)
                .background(Theme.accent.opacity(0.16), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text("\(effSex == .male ? "Male" : "Female") · age \(effAge)")
                    .font(.volo(17, weight: .semibold))
                    .foregroundStyle(.white)
                Text("Source: \(sourceText)")
                    .font(.volo(13))
                    .foregroundStyle(Theme.label(0.5))
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .background(Theme.white(0.05), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .strokeBorder(Theme.white(0.06), lineWidth: 1))
    }

    /// Where the summary's age and sex come from. Says so when Health is missing
    /// either one, rather than presenting the fallback as Health data.
    private var sourceText: String {
        if profile.useManual { return "Custom" }
        if health.healthAge == nil || health.healthSex == nil { return "Assumed — not set in Health" }
        return "Health app"
    }

    // MARK: - Custom profile

    private var customProfileCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text("Use a custom profile")
                    .font(.volo(16))
                    .foregroundStyle(.white)
                Spacer()
                Toggle("", isOn: Binding(
                    get: { profile.useManual },
                    set: { newValue in
                        withAnimation(.easeInOut(duration: 0.2)) { profile.useManual = newValue }
                    }))
                    .labelsHidden()
                    .tint(Theme.accent)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 15)

            if profile.useManual {
                VStack(spacing: 0) {
                    hairline(Theme.white(0.1))
                    HStack(spacing: 12) {
                        Text("Age")
                            .font(.volo(16))
                            .foregroundStyle(.white)
                        Spacer()
                        ageStepper
                    }
                    .padding(.vertical, 12)
                    hairline(Theme.white(0.08))
                    HStack(spacing: 12) {
                        Text("Biological sex")
                            .font(.volo(16))
                            .foregroundStyle(.white)
                        Spacer()
                        sexSegmented
                    }
                    .padding(.vertical, 14)
                }
                .padding(.horizontal, 16)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .background(Theme.white(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(Theme.white(0.06), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var ageStepper: some View {
        HStack(spacing: 2) {
            Button { profile.manualAge = max(10, profile.manualAge - 1) } label: {
                Image(systemName: "minus")
                    .font(.volo(18))
                    .frame(width: 42, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Text("\(profile.manualAge)")
                .font(.volo(17, weight: .semibold))
                .monospacedDigit()
                .frame(width: 40)
            Button { profile.manualAge = min(100, profile.manualAge + 1) } label: {
                Image(systemName: "plus")
                    .font(.volo(16))
                    .frame(width: 42, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(.white)
        .padding(2)
        .background(systemFill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        // Expose the two icon buttons as one standard adjustable control so
        // VoiceOver users swipe up/down to change age instead of hunting for
        // unlabeled "plus"/"minus" glyphs.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Age")
        .accessibilityValue("\(profile.manualAge)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: profile.manualAge = min(100, profile.manualAge + 1)
            case .decrement: profile.manualAge = max(10, profile.manualAge - 1)
            @unknown default: break
            }
        }
    }

    private var sexSegmented: some View {
        let male = profile.manualSexMale
        let thumb: CGFloat = 72
        return ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color(red: 120 / 255, green: 120 / 255, blue: 128 / 255).opacity(0.5))
                .frame(width: thumb, height: 28)
                .offset(x: male ? 0 : thumb)
                .animation(.timingCurve(0.32, 0.72, 0, 1, duration: 0.22), value: male)
            HStack(spacing: 0) {
                sexButton("Male", width: thumb, isSelected: male) { profile.manualSexMale = true }
                sexButton("Female", width: thumb, isSelected: !male) { profile.manualSexMale = false }
            }
        }
        .padding(2)
        .background(systemFill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private func sexButton(_ title: String, width: CGFloat, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.volo(14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: width, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    // MARK: - Health values

    private var healthCard: some View {
        VStack(spacing: 0) {
            healthRow("VO₂ Max samples", "\(health.history.count)")
            hairline(Theme.white(0.07))
            healthRow("Latest reading", latestReadingText)
            hairline(Theme.white(0.07))
            healthRow("Date of birth", health.healthAge.map { "→ age \($0)" } ?? "Not set")
            hairline(Theme.white(0.07))
            healthRow("Biological sex", health.healthSex.map { $0 == .male ? "Male" : "Female" } ?? "Not set")
        }
        .background(Theme.white(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(Theme.white(0.06), lineWidth: 1))
    }

    private var healthAppLink: some View {
        Button {
            // Current iOS no longer honors deep links to a specific Health
            // metric (VO₂ Max), so open the Health app to its Summary screen.
            openURL(URL(string: "x-apple-health://")!)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "heart.fill")
                    .font(.volo(15))
                    .foregroundStyle(Theme.accent)
                Text("Open in Apple Health")
                    .font(.volo(16))
                    .foregroundStyle(.white)
                Spacer()
                Image(systemName: "arrow.up.forward")
                    .font(.volo(13, weight: .semibold))
                    .foregroundStyle(Theme.label(0.5))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 15)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(Theme.white(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(Theme.white(0.06), lineWidth: 1))
    }

    private func healthRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.volo(16))
                .foregroundStyle(.white)
            Spacer()
            Text(value)
                .font(.volo(15))
                .monospacedDigit()
                .foregroundStyle(Theme.label(0.55))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private var latestReadingText: String {
        guard let date = health.latestSampleDate else { return "—" }
        if Calendar.current.isDateInToday(date) { return "Today" }
        if Calendar.current.isDateInYesterday(date) { return "Yesterday" }
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date)
    }

    // MARK: - Recent readings

    private var recentCard: some View {
        let items = recentReadings
        return VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack {
                    Text(item.date)
                        .font(.volo(15))
                        .foregroundStyle(Theme.label(0.8))
                    Spacer()
                    Text(item.value)
                        .font(.volo(15, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    Text("ml/kg·min")
                        .font(.volo(13))
                        .foregroundStyle(Theme.label(0.5))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 13)
                if index < items.count - 1 { hairline(Theme.white(0.07)) }
            }
        }
        .background(Theme.white(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(Theme.white(0.06), lineWidth: 1))
    }

    private var recentReadings: [(date: String, value: String)] {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM yyyy"
        return health.history.suffix(5).reversed().map {
            (formatter.string(from: $0.date), String(format: "%.1f", $0.value))
        }
    }

    // MARK: - Notifications

    private var notificationsCard: some View {
        HStack(spacing: 12) {
            Text("New reading alerts")
                .font(.volo(16))
                .foregroundStyle(.white)
            Spacer()
            Toggle("", isOn: Binding(
                get: { profile.notifyNewReadings },
                set: { newValue in
                    guard newValue else {
                        profile.notifyNewReadings = false
                        return
                    }
                    // Only ask for permission at the moment the user opts in, so
                    // the system prompt arrives with context rather than at
                    // first launch. If they decline, the toggle goes back off
                    // instead of sitting on and silently doing nothing.
                    Task {
                        let granted = await HealthBackgroundMonitor.shared.requestNotificationPermission()
                        // Before flipping the flag, so the observer can't fire
                        // in between and announce the existing reading.
                        if granted { await HealthBackgroundMonitor.shared.markLatestReadingNotified() }
                        profile.notifyNewReadings = granted
                        notificationsDenied = !granted
                    }
                }))
                .labelsHidden()
                .tint(Theme.accent)
                .accessibilityLabel("New reading alerts")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 15)
        .background(Theme.white(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(Theme.white(0.06), lineWidth: 1))
    }

    private var notificationsFootnote: String {
        if notificationsDenied {
            return "Notifications are turned off for Volo in iOS Settings. Enable them there to get new reading alerts."
        }
        return "Get a notification when a new Cardio Fitness reading lands in Health, usually within an hour of an outdoor walk, run, or hike. iOS decides when to wake Volo, so alerts aren't instant."
    }

    // MARK: - Experimental

    private var experimentalCard: some View {
        HStack(spacing: 12) {
            Text("Remember AI insights")
                .font(.volo(16))
                .foregroundStyle(.white)
            Spacer()
            Toggle("", isOn: Binding(
                get: { profile.cacheInsights },
                set: { newValue in profile.cacheInsights = newValue }))
                .labelsHidden()
                .tint(Theme.accent)
                .accessibilityLabel("Remember AI insights")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 15)
        .background(Theme.white(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(Theme.white(0.06), lineWidth: 1))
    }

    // MARK: - Shared bits

    private var systemFill: Color {
        Color(red: 120 / 255, green: 120 / 255, blue: 128 / 255).opacity(0.24)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.volo(12, weight: .semibold))
            .tracking(12 * 0.06)
            .foregroundStyle(Theme.label(0.5))
            .padding(.horizontal, 4)
            .padding(.bottom, 10)
    }

    private func footnote(_ text: String) -> some View {
        Text(text)
            .font(.volo(12))
            .lineSpacing(12 * 0.5)
            .foregroundStyle(Theme.label(0.5))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
            .padding(.top, 10)
    }

    private func hairline(_ color: Color) -> some View {
        Rectangle().fill(color).frame(height: 0.5)
    }
}
