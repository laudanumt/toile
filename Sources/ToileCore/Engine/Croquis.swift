import Foundation
import CoreGraphics

/// A front-view figure with the measurement landmarks marked on it.
///
/// Coordinates are fractions of the drawing box (0–1 across, 0–1 down), so the figure
/// scales to any size. Proportions follow the nine-head croquis used for fashion
/// drawing rather than life proportions.
///
/// This is a schematic, not artwork: its job is to say *where* a measurement is taken,
/// clearly enough to be read at a glance.
public enum Croquis {

    public typealias Point = CGPoint

    // MARK: vertical levels
    //
    // Read off the traced figure itself, not assumed: both images are normalised so
    // the head sits at 0.02, the feet at 0.98, and the centre line at x = 0.5.

    public static let chin: CGFloat = 0.125
    public static let neckBase: CGFloat = 0.168
    public static let shoulder: CGFloat = 0.198
    public static let bustLevel: CGFloat = 0.262
    public static let armscyeBottom: CGFloat = 0.292
    public static let underBust: CGFloat = 0.315
    public static let waist: CGFloat = 0.356
    public static let highHip: CGFloat = 0.402
    public static let hip: CGFloat = 0.455
    public static let crotch: CGFloat = 0.478
    public static let knee: CGFloat = 0.695
    public static let ankle: CGFloat = 0.935
    public static let floor: CGFloat = 0.975

    // MARK: landmarks

    public static let centre: CGFloat = 0.5

    public static let hpsLeft  = Point(x: 0.467, y: 0.172)
    public static let hpsRight = Point(x: 0.533, y: 0.172)
    /// Low point shoulder: the shoulder tip, where the arm joins.
    public static let lpsLeft  = Point(x: 0.335, y: shoulder)
    public static let lpsRight = Point(x: 0.665, y: shoulder)
    /// Centre front neck, the hollow at the base of the throat.
    public static let cfn = Point(x: centre, y: 0.182)
    /// Centre back neck, the nape. Behind the body, so it is drawn dashed.
    public static let cbn = Point(x: centre, y: 0.160)

    public static let armscyeLeft  = Point(x: 0.372, y: armscyeBottom)
    public static let armscyeRight = Point(x: 0.628, y: armscyeBottom)
    public static let bustLeft  = Point(x: 0.428, y: bustLevel)
    public static let bustRight = Point(x: 0.572, y: bustLevel)

    public static let waistLeft  = Point(x: 0.385, y: waist)
    public static let waistRight = Point(x: 0.615, y: waist)
    public static let hipLeft  = Point(x: 0.365, y: hip)
    public static let hipRight = Point(x: 0.635, y: hip)

    public static let elbowRight = Point(x: 0.722, y: 0.372)
    public static let wristRight = Point(x: 0.735, y: 0.492)
    public static let bicepRight = Point(x: 0.700, y: 0.268)
    public static let thighRight = Point(x: 0.600, y: 0.545)
    public static let kneeRight  = Point(x: 0.565, y: knee)
    public static let ankleRight = Point(x: 0.540, y: ankle)
    public static let floorPoint = Point(x: centre, y: floor)

    // MARK: what a measurement looks like on the figure

    public enum Mark: Equatable, Sendable {
        /// A line from one landmark to another.
        case line(Point, Point)
        /// A level across the body, drawn as a horizontal band at this height.
        case girth(y: CGFloat, halfWidth: CGFloat)
        /// A path through several points, for measurements that follow the body.
        case path([Point])
    }

    /// Where a standard measurement sits. Returns nothing for measurements that have
    /// no sensible front view, rather than drawing something misleading.
    public static func marks(for standardID: String) -> [Mark] {
        switch standardID {
        case "front_armhole":
            return [.path([lpsLeft, Point(x: 0.352, y: 0.240), armscyeLeft])]
        case "back_armhole":
            return [.path([lpsRight, Point(x: 0.648, y: 0.240), armscyeRight])]

        case "lps_across_back":
            return [.line(lpsLeft, lpsRight)]
        case "hps_neck_opening":
            return [.line(hpsLeft, hpsRight)]
        case "lps_to_cbn":
            return [.line(lpsRight, cbn)]
        case "lps_to_cfn":
            return [.line(lpsLeft, cfn)]

        case "total_bust", "total_chest":
            return [.girth(y: bustLevel, halfWidth: 0.130)]
        case "total_under_bust":
            return [.girth(y: underBust, halfWidth: 0.120)]
        case "total_waist", "waist_above_navel":
            return [.girth(y: waist, halfWidth: 0.115)]
        case "waist_lower":
            return [.girth(y: waist + 0.024, halfWidth: 0.120)]
        case "total_high_hip":
            return [.girth(y: highHip, halfWidth: 0.125)]
        case "total_hip":
            return [.girth(y: hip, halfWidth: 0.135)]
        case "bicep_circumference":
            return [.girth(y: bicepRight.y, halfWidth: 0.028)]
        case "wrist_circumference":
            return [.girth(y: wristRight.y, halfWidth: 0.018)]
        case "thigh_circumference":
            return [.girth(y: thighRight.y, halfWidth: 0.055)]

        case "bust_point_to_bust_point":
            return [.line(bustLeft, bustRight)]
        case "hps_to_bust_point":
            return [.line(hpsLeft, bustLeft)]
        case "lps_to_bp":
            return [.line(lpsLeft, bustLeft)]

        case "hps_to_waist_front":
            return [.line(hpsLeft, Point(x: hpsLeft.x, y: waist))]
        case "hps_to_waist_back":
            return [.line(hpsRight, Point(x: hpsRight.x, y: waist))]
        case "cfn_to_waist":
            return [.line(cfn, Point(x: centre, y: waist))]
        case "cfn_to_mid_knee":
            return [.line(cfn, Point(x: centre, y: knee))]
        case "cfn_to_floor":
            return [.line(cfn, floorPoint)]
        case "cbn_to_waist":
            return [.line(cbn, Point(x: centre, y: waist))]
        case "cbn_to_mid_knee":
            return [.line(cbn, Point(x: centre, y: knee))]
        case "cbn_to_floor":
            return [.line(cbn, floorPoint)]

        case "outseam":
            return [.line(waistRight, Point(x: 0.560, y: floor))]
        case "side_waist_to_ankle":
            return [.line(waistRight, ankleRight)]
        case "crotch_depth":
            return [.line(Point(x: centre, y: waist), Point(x: centre, y: crotch))]
        case "crotch_length":
            return [.path([Point(x: centre, y: waist),
                           Point(x: centre, y: crotch),
                           Point(x: centre, y: waist - 0.002)])]
        case "inseam":
            return [.line(Point(x: 0.520, y: crotch), Point(x: 0.534, y: floor))]

        case "lps_to_elbow":
            return [.path([lpsRight, elbowRight])]
        case "lps_to_wrist":
            return [.path([lpsRight, elbowRight, wristRight])]
        case "sleeve_length":
            return [.path([lpsRight, elbowRight, wristRight])]
        case "sleeve_circumference":
            return [.girth(y: wristRight.y - 0.008, halfWidth: 0.024)]

        default:
            return []
        }
    }

    /// Whether the figure can show this measurement at all.
    public static func canShow(_ standardID: String) -> Bool {
        !marks(for: standardID).isEmpty
    }

    /// Measurements taken round the back, drawn dashed because the front view can
    /// only suggest where they go.
    public static let behindTheBody: Set<String> = [
        "back_armhole", "lps_to_cbn", "cbn_to_waist", "cbn_to_mid_knee",
        "cbn_to_floor", "hps_to_waist_back", "lps_across_back", "crotch_length"
    ]

    /// Which traced figure suits a sheet: the menswear form measures chest where the
    /// womenswear one measures bust, which is enough to tell them apart.
    public enum Figure: String, Sendable { case womens, mens }

    public static func figure(for sheet: MeasurementSheet) -> Figure {
        let ids = Set(sheet.rows.compactMap(\.standardID))
        if ids.contains("total_chest") && !ids.contains("total_bust") { return .mens }
        return .womens
    }
}
