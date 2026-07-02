import SwiftUI

/// A horizontal strip showing the four fitness bands as colored segments,
/// with a marker indicating where the current value falls.
struct GaugeStrip: View {
    let value: Double
    let sex: Biosex
    let age: Int

    private var bands: [FitnessBandDisplay] {
        VO2MaxClassifier.bands(for: sex, age: age)
    }

    private var domainUpper: Double {
        (bands[bands.count - 2].upperBound ?? 60) * 1.25
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                HStack(spacing: 1) {
                    ForEach(bands) { band in
                        Rectangle()
                            .fill(band.level.color.opacity(0.9))
                            .frame(width: segmentWidth(for: band, totalWidth: geo.size.width))
                    }
                }
                .clipShape(Capsule())

                Capsule()
                    .fill(Color.white)
                    .frame(width: 3, height: geo.size.height + 6)
                    .offset(x: markerOffset(totalWidth: geo.size.width) - 1.5, y: -3)
            }
        }
    }

    private func segmentWidth(for band: FitnessBandDisplay, totalWidth: CGFloat) -> CGFloat {
        let span = (band.upperBound ?? domainUpper) - band.lowerBound
        return totalWidth * CGFloat(span / domainUpper)
    }

    private func markerOffset(totalWidth: CGFloat) -> CGFloat {
        let clamped = min(max(value, 0), domainUpper)
        return totalWidth * CGFloat(clamped / domainUpper)
    }
}
