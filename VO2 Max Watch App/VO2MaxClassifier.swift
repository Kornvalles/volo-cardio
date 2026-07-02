import Foundation
import SwiftUI

enum Biosex {
    case male, female
}

enum FitnessLevel: String, CaseIterable, Identifiable {
    case low = "Low"
    case belowAverage = "Below Average"
    case aboveAverage = "Above Average"
    case high = "High"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .low: return .red
        case .belowAverage: return .orange
        case .aboveAverage: return .green
        case .high: return Color(red: 0.25, green: 0.55, blue: 1.0)
        }
    }
}

/// Age-band boundaries (mL/kg/min) for a single sex.
struct AgeBandThresholds {
    let ageRange: ClosedRange<Int>
    /// Values below this are "Low".
    let lowUpper: Double
    /// Values from `lowUpper` up to (not including) this are "Below Average".
    let belowAverageUpper: Double
    /// Values from `belowAverageUpper` up to and including this are "Above Average"; above it is "High".
    let aboveAverageUpper: Double
}

struct FitnessBandDisplay: Identifiable {
    let id = UUID()
    let level: FitnessLevel
    let rangeLabel: String
    let lowerBound: Double
    let upperBound: Double?
}

/// Classifies a VO2 Max reading into a fitness level and compares it against published research.
///
/// Level thresholds mirror the four-tier Cardio Fitness system Apple shows in the Health app
/// (Low / Below Average / Above Average / High), sourced from Apple's "Track your cardio fitness
/// levels" support article (support.apple.com/108790) and Apple's 2021 whitepaper "Using Apple
/// Watch to Estimate Cardio Fitness with VO2max," both of which are age- and sex-stratified.
///
/// The population median used for comparison comes from the FRIEND Registry (Kaminsky et al.,
/// "Reference Standards for Cardiorespiratory Fitness Measured With Cardiopulmonary Exercise
/// Testing," Mayo Clinic Proceedings, 2015), a peer-reviewed dataset of ~5,000 directly measured
/// treadmill VO2max tests across US adults.
enum VO2MaxClassifier {

    static let maleThresholds: [AgeBandThresholds] = [
        AgeBandThresholds(ageRange: 20...29, lowUpper: 34, belowAverageUpper: 41, aboveAverageUpper: 52),
        AgeBandThresholds(ageRange: 30...39, lowUpper: 33, belowAverageUpper: 39, aboveAverageUpper: 52),
        AgeBandThresholds(ageRange: 40...49, lowUpper: 32, belowAverageUpper: 38, aboveAverageUpper: 50),
        AgeBandThresholds(ageRange: 50...59, lowUpper: 28, belowAverageUpper: 35, aboveAverageUpper: 47),
        AgeBandThresholds(ageRange: 60...200, lowUpper: 24, belowAverageUpper: 30, aboveAverageUpper: 42),
    ]

    static let femaleThresholds: [AgeBandThresholds] = [
        AgeBandThresholds(ageRange: 20...29, lowUpper: 27, belowAverageUpper: 33, aboveAverageUpper: 42),
        AgeBandThresholds(ageRange: 30...39, lowUpper: 26, belowAverageUpper: 32, aboveAverageUpper: 41),
        AgeBandThresholds(ageRange: 40...49, lowUpper: 24, belowAverageUpper: 30, aboveAverageUpper: 40),
        AgeBandThresholds(ageRange: 50...59, lowUpper: 21, belowAverageUpper: 26, aboveAverageUpper: 36),
        AgeBandThresholds(ageRange: 60...200, lowUpper: 18, belowAverageUpper: 23, aboveAverageUpper: 32),
    ]

    /// FRIEND Registry 50th-percentile VO2max (mL/kg/min) by age decade and sex.
    static let friendMedianMale: [(ClosedRange<Int>, Double)] = [
        (20...29, 48.0), (30...39, 42.4), (40...49, 37.8),
        (50...59, 32.6), (60...69, 28.2), (70...200, 24.4),
    ]
    static let friendMedianFemale: [(ClosedRange<Int>, Double)] = [
        (20...29, 37.6), (30...39, 30.2), (40...49, 26.7),
        (50...59, 23.4), (60...69, 20.0), (70...200, 18.3),
    ]

    static func thresholds(for sex: Biosex, age: Int) -> AgeBandThresholds {
        let table = sex == .male ? maleThresholds : femaleThresholds
        if let match = table.first(where: { $0.ageRange.contains(age) }) {
            return match
        }
        return age < table[0].ageRange.lowerBound ? table[0] : table[table.count - 1]
    }

    static func level(for value: Double, sex: Biosex, age: Int) -> FitnessLevel {
        let t = thresholds(for: sex, age: age)
        if value < t.lowUpper { return .low }
        if value < t.belowAverageUpper { return .belowAverage }
        if value <= t.aboveAverageUpper { return .aboveAverage }
        return .high
    }

    static func researchMedian(for sex: Biosex, age: Int) -> Double {
        let table = sex == .male ? friendMedianMale : friendMedianFemale
        if let match = table.first(where: { $0.0.contains(age) }) {
            return match.1
        }
        return age < table[0].0.lowerBound ? table[0].1 : table[table.count - 1].1
    }

    static func bands(for sex: Biosex, age: Int) -> [FitnessBandDisplay] {
        let t = thresholds(for: sex, age: age)
        return [
            FitnessBandDisplay(level: .low, rangeLabel: "< \(Int(t.lowUpper))", lowerBound: 0, upperBound: t.lowUpper),
            FitnessBandDisplay(level: .belowAverage, rangeLabel: "\(Int(t.lowUpper))–\(Int(t.belowAverageUpper) - 1)", lowerBound: t.lowUpper, upperBound: t.belowAverageUpper),
            FitnessBandDisplay(level: .aboveAverage, rangeLabel: "\(Int(t.belowAverageUpper))–\(Int(t.aboveAverageUpper))", lowerBound: t.belowAverageUpper, upperBound: t.aboveAverageUpper),
            FitnessBandDisplay(level: .high, rangeLabel: "> \(Int(t.aboveAverageUpper))", lowerBound: t.aboveAverageUpper, upperBound: nil),
        ]
    }
}
