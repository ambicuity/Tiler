import SwiftUI

/// The few design constants Tiler owns. Colors, materials and type come from the system.
enum TilerMetrics {
    static let spacingXS: CGFloat = 4
    static let spacingS: CGFloat = 8
    static let spacingM: CGFloat = 12
    static let spacingL: CGFloat = 16
    static let spacingXL: CGFloat = 24

    static let radiusS: CGFloat = 6
    static let radiusM: CGFloat = 10
    static let radiusL: CGFloat = 16

    static let glyphSize = CGSize(width: 26, height: 18)
    static let largeGlyphSize = CGSize(width: 44, height: 30)
    static let popoverWidth: CGFloat = 340

    /// Short and physical; no bounce. Nil when motion should be removed.
    static func animation(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .snappy(duration: 0.18)
    }
}
