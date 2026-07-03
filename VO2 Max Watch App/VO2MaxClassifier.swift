import Foundation

enum Biosex {
    case male, female
}

/// The five fitness levels shown throughout the app, from the design's
/// five-segment ring and five-row category scale.
enum FitnessLevel: Int, CaseIterable, Identifiable, Comparable {
    case low, belowAverage, average, aboveAverage, high

    var id: Int { rawValue }

    static func < (lhs: FitnessLevel, rhs: FitnessLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    /// Full name — category screen rows and headline ("Above Average").
    var name: String {
        switch self {
        case .low: return "Low"
        case .belowAverage: return "Below Average"
        case .average: return "Average"
        case .aboveAverage: return "Above Average"
        case .high: return "High"
        }
    }

    /// Short name — labels around the ring ("Above").
    var ringLabel: String {
        switch self {
        case .low: return "Low"
        case .belowAverage: return "Below"
        case .average: return "Average"
        case .aboveAverage: return "Above"
        case .high: return "High"
        }
    }

    /// Compact name — watch pill and complications ("Above Avg").
    var compactName: String {
        switch self {
        case .low: return "Low"
        case .belowAverage: return "Below Avg"
        case .average: return "Average"
        case .aboveAverage: return "Above Avg"
        case .high: return "High"
        }
    }

    /// Where the level sits in the population, for the category description
    /// ("… sits in the top third.").
    var standing: String {
        switch self {
        case .low: return "in the lowest band"
        case .belowAverage: return "in the lower half"
        case .average: return "around the middle"
        case .aboveAverage: return "in the top third"
        case .high: return "in the top band"
        }
    }
}

/// The four boundaries (mL/kg/min) splitting an age/sex group into five levels.
struct LevelThresholds {
    let ageRange: ClosedRange<Int>
    /// Ascending: low/belowAverage, belowAverage/average, average/aboveAverage, aboveAverage/high.
    let bounds: [Double]
}

struct FitnessBandDisplay: Identifiable {
    let level: FitnessLevel
    /// Range label formatted like the design: "< 35", "35–41", "> 53".
    let rangeLabel: String
    let lowerBound: Double?
    let upperBound: Double?

    var id: Int { level.rawValue }
}

/// Classifies a VO2 Max reading into one of five fitness levels
/// (Low / Below Average / Average / Above Average / High).
///
/// Boundaries approximate the quintile (20th/40th/60th/80th percentile)
/// cardiorespiratory-fitness reference standards used by the American College
/// of Sports Medicine, which draw on the FRIEND Registry (Kaminsky et al.,
/// Mayo Clinic Proceedings, 2015). Tables cover ages 20–69; outside that range
/// the nearest band is used.
enum VO2MaxClassifier {

    static let maleThresholds: [LevelThresholds] = [
        LevelThresholds(ageRange: 20...29, bounds: [40, 46, 52, 60]),
        LevelThresholds(ageRange: 30...39, bounds: [35, 41, 46, 53]),
        LevelThresholds(ageRange: 40...49, bounds: [31, 37, 41, 47]),
        LevelThresholds(ageRange: 50...59, bounds: [27, 31, 35, 41]),
        LevelThresholds(ageRange: 60...200, bounds: [23, 27, 30, 35]),
    ]

    static let femaleThresholds: [LevelThresholds] = [
        LevelThresholds(ageRange: 20...29, bounds: [31, 36, 41, 47]),
        LevelThresholds(ageRange: 30...39, bounds: [25, 29, 33, 38]),
        LevelThresholds(ageRange: 40...49, bounds: [22, 26, 29, 33]),
        LevelThresholds(ageRange: 50...59, bounds: [19, 23, 25, 29]),
        LevelThresholds(ageRange: 60...200, bounds: [17, 19, 22, 25]),
    ]

    static func thresholds(for sex: Biosex, age: Int) -> LevelThresholds {
        let table = sex == .male ? maleThresholds : femaleThresholds
        if let match = table.first(where: { $0.ageRange.contains(age) }) {
            return match
        }
        return age < table[0].ageRange.lowerBound ? table[0] : table[table.count - 1]
    }

    static func level(for value: Double, sex: Biosex, age: Int) -> FitnessLevel {
        let b = thresholds(for: sex, age: age).bounds
        if value < b[0] { return .low }
        if value < b[1] { return .belowAverage }
        if value < b[2] { return .average }
        if value <= b[3] { return .aboveAverage }
        return .high
    }

    static func bands(for sex: Biosex, age: Int) -> [FitnessBandDisplay] {
        let b = thresholds(for: sex, age: age).bounds
        func i(_ v: Double) -> String { String(Int(v)) }
        return [
            FitnessBandDisplay(level: .low, rangeLabel: "< \(i(b[0]))", lowerBound: nil, upperBound: b[0]),
            FitnessBandDisplay(level: .belowAverage, rangeLabel: "\(i(b[0]))–\(i(b[1]))", lowerBound: b[0], upperBound: b[1]),
            FitnessBandDisplay(level: .average, rangeLabel: "\(i(b[1]))–\(i(b[2]))", lowerBound: b[1], upperBound: b[2]),
            FitnessBandDisplay(level: .aboveAverage, rangeLabel: "\(i(b[2]))–\(i(b[3]))", lowerBound: b[2], upperBound: b[3]),
            FitnessBandDisplay(level: .high, rangeLabel: "> \(i(b[3]))", lowerBound: b[3], upperBound: nil),
        ]
    }

    /// The label for the user's age band, e.g. "30–39" or "60+".
    static func ageBandLabel(for sex: Biosex, age: Int) -> String {
        let range = thresholds(for: sex, age: age).ageRange
        if range.upperBound >= 200 { return "\(range.lowerBound)+" }
        return "\(range.lowerBound)–\(range.upperBound)"
    }

    /// Position of a value on the five-segment ring: the active level and the
    /// 0…1 fraction through that level's band. Open-ended bands reuse the
    /// adjacent band's span so the marker keeps moving sensibly.
    static func ringPosition(for value: Double, sex: Biosex, age: Int) -> (level: FitnessLevel, fraction: Double) {
        let b = thresholds(for: sex, age: age).bounds
        let level = self.level(for: value, sex: sex, age: age)
        let fraction: Double
        switch level {
        case .low:
            fraction = value / b[0]
        case .belowAverage:
            fraction = (value - b[0]) / (b[1] - b[0])
        case .average:
            fraction = (value - b[1]) / (b[2] - b[1])
        case .aboveAverage:
            fraction = (value - b[2]) / (b[3] - b[2])
        case .high:
            fraction = (value - b[3]) / (b[3] - b[2])
        }
        return (level, min(max(fraction, 0), 1))
    }
}
