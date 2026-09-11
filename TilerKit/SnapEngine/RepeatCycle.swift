/// Pressing the same half shortcut again steps its size: ½ → ⅔ → ⅓ → ½, staying on the
/// same side. Other regions don't cycle.
public enum RepeatCycle {
    public static let fractions: [Double] = [0.5, 2.0 / 3.0, 1.0 / 3.0]

    public static func supports(_ region: SnapRegion) -> Bool {
        switch region {
        case .leftHalf, .rightHalf, .topHalf, .bottomHalf: true
        default: false
        }
    }

    /// The unit rect for `region` after `step` repeated presses (0 = the plain half).
    public static func unitRect(for region: SnapRegion, step: Int) -> UnitRect? {
        let fraction = fractions[((step % fractions.count) + fractions.count) % fractions.count]
        switch region {
        case .leftHalf: return UnitRect(x: 0, y: 0, width: fraction, height: 1)
        case .rightHalf: return UnitRect(x: 1 - fraction, y: 0, width: fraction, height: 1)
        case .topHalf: return UnitRect(x: 0, y: 0, width: 1, height: fraction)
        case .bottomHalf: return UnitRect(x: 0, y: 1 - fraction, width: 1, height: fraction)
        default: return nil
        }
    }
}
