import SwiftUI
import Charts

struct PhoneRootView: View {
    @EnvironmentObject var health: HealthKitManager

    @State private var showEdit = false
    @State private var shareImage: Image?
    @State private var exportURL: URL?
    @State private var appeared = false

    private var level: FitnessLevel? {
        guard let value = health.latestVO2Max else { return nil }
        return VO2MaxClassifier.level(for: value, sex: health.effectiveSex, age: health.effectiveAge)
    }

    private var researchMedian: Double {
        VO2MaxClassifier.researchMedian(for: health.effectiveSex, age: health.effectiveAge)
    }

    private var bands: [FitnessBandDisplay] {
        VO2MaxClassifier.bands(for: health.effectiveSex, age: health.effectiveAge)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    heroCard
                        .staggered(appeared, index: 0)

                    if health.latestVO2Max != nil {
                        actionButtons
                            .staggered(appeared, index: 1)
                        levelsCard
                            .staggered(appeared, index: 2)
                        trendCard
                            .staggered(appeared, index: 3)
                    }
                    sourceFootnote
                        .staggered(appeared, index: 4)
                }
                .padding()
            }
            .background(backdrop.ignoresSafeArea())
            .navigationTitle("VO2 Max")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showEdit = true
                    } label: {
                        Image(systemName: "person.crop.circle")
                            .font(.title3)
                    }
                }
            }
            .sheet(isPresented: $showEdit) {
                EditProfileView().environmentObject(health)
            }
            .sensoryFeedback(.success, trigger: level)
            .task(id: taskKey) { await prepareShareArtifacts() }
            .onAppear {
                withAnimation(.spring(response: 0.7, dampingFraction: 0.85)) { appeared = true }
            }
        }
        .tint(level?.color ?? .accentColor)
    }

    private var backdrop: some View {
        LinearGradient(
            colors: [(level?.color ?? .blue).opacity(0.16), Color(.systemGroupedBackground)],
            startPoint: .top, endPoint: .center
        )
        .background(Color(.systemGroupedBackground))
    }

    // MARK: - Hero

    private var heroCard: some View {
        VStack(spacing: 0) {
            if let value = health.latestVO2Max {
                Text("CURRENT VO₂ MAX")
                    .font(.caption).fontWeight(.semibold)
                    .foregroundStyle(.secondary)
                    .tracking(1.5)
                    .padding(.top, 4)
                    .padding(.bottom, 14)

                RadialGauge(value: value, sex: health.effectiveSex, age: health.effectiveAge)
                    .frame(height: 236)

                HStack(spacing: 0) {
                    heroStat(title: "You", value: String(format: "%.1f", value), tint: level?.color ?? .primary)
                    Divider().frame(height: 30)
                    heroStat(title: "Avg · age \(health.effectiveAge)", value: String(format: "%.0f", researchMedian), tint: .secondary)
                    Divider().frame(height: 30)
                    heroStat(title: "Level", value: level?.rawValue ?? "—", tint: level?.color ?? .primary, small: true)
                }
                .padding(.top, -8)

                if let date = health.latestSampleDate {
                    Text("Updated \(date.formatted(.relative(presentation: .named)))")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 10)
                }
            } else {
                emptyState
                    .padding(.vertical, 8)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 26))
        .overlay(RoundedRectangle(cornerRadius: 26).stroke(.white.opacity(0.06), lineWidth: 1))
        .shadow(color: .black.opacity(0.08), radius: 14, y: 6)
    }

    private func heroStat(title: String, value: String, tint: Color, small: Bool = false) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: small ? 15 : 20, weight: .bold, design: .rounded))
                .foregroundStyle(tint)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var emptyState: some View {
        if let error = health.authorizationError {
            Image(systemName: "heart.text.square").font(.largeTitle).foregroundStyle(.secondary)
            Text(error).font(.subheadline).multilineTextAlignment(.center).foregroundStyle(.secondary)
        } else if health.authorizationRequested {
            Image(systemName: "figure.run.circle").font(.largeTitle).foregroundStyle(.secondary)
            Text("No VO2 Max reading yet").font(.headline)
            Text("Take an outdoor walk, run, or hike with your Apple Watch to generate a Cardio Fitness estimate.")
                .font(.subheadline).multilineTextAlignment(.center).foregroundStyle(.secondary)
        } else {
            ProgressView().padding(.vertical, 8)
            Text("Reading Health data…").font(.subheadline).foregroundStyle(.secondary)
        }
    }

    // MARK: - Share / Export

    private var actionButtons: some View {
        HStack(spacing: 12) {
            if let shareImage {
                ShareLink(item: shareImage,
                          preview: SharePreview("My VO2 Max", image: shareImage)) {
                    actionLabel("Share", systemImage: "square.and.arrow.up", filled: true)
                }
            } else {
                actionLabel("Share", systemImage: "square.and.arrow.up", filled: true)
                    .opacity(0.5)
            }

            if let exportURL {
                ShareLink(item: exportURL) {
                    actionLabel("Export CSV", systemImage: "tablecells", filled: false)
                }
            } else {
                actionLabel("Export CSV", systemImage: "tablecells", filled: false)
                    .opacity(0.5)
            }
        }
    }

    private func actionLabel(_ title: String, systemImage: String, filled: Bool) -> some View {
        Label(title, systemImage: systemImage)
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .foregroundStyle(filled ? .white : (level?.color ?? .accentColor))
            .background {
                if filled {
                    Capsule().fill(
                        LinearGradient(colors: [(level?.color ?? .accentColor),
                                                (level?.color ?? .accentColor).opacity(0.75)],
                                       startPoint: .top, endPoint: .bottom)
                    )
                } else {
                    Capsule().fill(.regularMaterial)
                        .overlay(Capsule().stroke((level?.color ?? .accentColor).opacity(0.35), lineWidth: 1))
                }
            }
            .shadow(color: filled ? (level?.color ?? .accentColor).opacity(0.35) : .clear, radius: 8, y: 4)
    }

    // MARK: - Levels

    private var levelsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Your Levels").font(.headline)
                Spacer()
                Text("\(health.effectiveSex == .male ? "Male" : "Female") · age \(health.effectiveAge)")
                    .font(.caption).foregroundStyle(.secondary)
            }

            ForEach(bands) { band in
                HStack(spacing: 12) {
                    Circle().fill(band.level.color).frame(width: 12, height: 12)
                        .shadow(color: band.level.color.opacity(band.level == level ? 0.6 : 0), radius: 4)
                    Text(band.level.rawValue)
                        .fontWeight(band.level == level ? .bold : .regular)
                    Spacer()
                    Text("\(band.rangeLabel) mL/kg/min")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if band.level == level {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(band.level.color)
                    }
                }
                .padding(.vertical, 9).padding(.horizontal, 12)
                .background(
                    band.level == level ? band.level.color.opacity(0.12) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 12)
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22))
    }

    // MARK: - Trend

    private var trendCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("12-Month Trend").font(.headline)

            if health.history.count >= 2 {
                Chart(health.history) { point in
                    AreaMark(x: .value("Date", point.date), y: .value("VO2 Max", point.value))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(
                            LinearGradient(colors: [(level?.color ?? .blue).opacity(0.35), .clear],
                                           startPoint: .top, endPoint: .bottom)
                        )
                    LineMark(x: .value("Date", point.date), y: .value("VO2 Max", point.value))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(level?.color ?? .blue)
                        .lineStyle(StrokeStyle(lineWidth: 2.5))
                    PointMark(x: .value("Date", point.date), y: .value("VO2 Max", point.value))
                        .foregroundStyle(level?.color ?? .blue)
                        .symbolSize(24)
                }
                .frame(height: 200)

                if let first = health.history.first, let last = health.history.last {
                    let delta = last.value - first.value
                    Label(String(format: "%@%.1f mL/kg/min over the last year", delta >= 0 ? "+" : "", delta),
                          systemImage: delta >= 0 ? "arrow.up.right" : "arrow.down.right")
                        .font(.subheadline).fontWeight(.medium)
                        .foregroundStyle(delta >= 0 ? .green : .red)
                }
            } else {
                Text("Not enough history yet — VO2 Max readings appear after outdoor workouts tracked with Apple Watch.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22))
    }

    private var sourceFootnote: some View {
        Text("Levels use age/sex-adjusted Cardio Fitness thresholds from Apple's Health app; the population average is the 50th-percentile from the FRIEND Registry (Mayo Clinic Proceedings, 2015).")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal)
    }

    // MARK: - Share artifact generation

    private var taskKey: String {
        "\(health.latestVO2Max ?? -1)-\(health.history.count)-\(health.effectiveAge)-\(health.effectiveSex == .male)"
    }

    @MainActor
    private func prepareShareArtifacts() async {
        guard let value = health.latestVO2Max else {
            shareImage = nil
            exportURL = nil
            return
        }

        let card = ShareCard(value: value,
                             sex: health.effectiveSex,
                             age: health.effectiveAge,
                             median: researchMedian,
                             date: health.latestSampleDate)
        let renderer = ImageRenderer(content: card)
        renderer.scale = UIScreen.main.scale
        if let ui = renderer.uiImage {
            shareImage = Image(uiImage: ui)
        }

        exportURL = writeCSV()
    }

    private func writeCSV() -> URL? {
        guard !health.history.isEmpty else { return nil }
        let formatter = ISO8601DateFormatter()
        var csv = "Date,VO2Max_mL_kg_min\n"
        for point in health.history {
            csv += "\(formatter.string(from: point.date)),\(String(format: "%.1f", point.value))\n"
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("VO2Max-Export.csv")
        do {
            try csv.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }
}

/// Staggered fade-and-rise entrance for stacked cards.
private extension View {
    func staggered(_ appeared: Bool, index: Int) -> some View {
        self
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 24)
            .animation(.spring(response: 0.65, dampingFraction: 0.85).delay(Double(index) * 0.07), value: appeared)
    }
}
