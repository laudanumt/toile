import Foundation

/// Starting points for a measurement block.
///
/// These are transcriptions of real drafting sheets, not invented formulas. Each row's
/// note says which step of the original it came from, so a value can always be traced
/// back to the page it was taken from.
public struct MeasurementTemplate: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let detail: String
    public let sheet: MeasurementSheet

    public init(id: String, name: String, detail: String, sheet: MeasurementSheet) {
        self.id = id; self.name = name; self.detail = detail; self.sheet = sheet
    }
}

public enum MeasurementTemplates {

    public static var all: [MeasurementTemplate] { [blank, womensModel, mensModel, sleeveDraft] }

    public static let blank = MeasurementTemplate(
        id: "blank",
        name: "Blank",
        detail: "One measurement you type in, one worked out from it.",
        sheet: MeasurementSheet(rows: [
            SheetRow(key: "measurement_1", label: "Measurement 1", inputValue: 0),
            SheetRow(key: "derived_1", label: "Derived", formula: "measurement_1 / 2")
        ], workingUnit: .inch, displayUnit: .inch, precision: .eighth)
    )

    /// Two-piece sleeve draft, Week 6 Day 1.
    ///
    /// Change AH Front, AH Back or the ease and every cap length follows. The ease is a
    /// row of its own because the sheet offers it as a choice: 1/4" for more ease,
    /// 3/8" standard, 1/2" for almost none.
    /// The ones offered as templates: everything except the empty sheet, which is
    /// just "a new measurements block".
    public static var builtIns: [MeasurementTemplate] { all.filter { $0.id != "blank" } }

    public static let sleeveDraft = MeasurementTemplate(
        id: "sleeve-draft",
        name: "Sleeve draft (two-piece)",
        detail: "Cap height, front and back cap lengths, elbow, and the top/under sleeve split.",
        sheet: MeasurementSheet(rows: [
            SheetRow(key: "ah_front", label: "Front armhole", inputValue: 10.125 * millimetresPerInch,
                     note: "Measure the front armhole, with SS marked on the side panel"),
            SheetRow(key: "ah_back", label: "Back armhole", inputValue: 11 * millimetresPerInch,
                     note: "Measure the back armhole, with SS marked on the side panel"),
            SheetRow(key: "ease", label: "Sleeve cap ease", inputValue: 0.375 * millimetresPerInch,
                     note: "1/4 more ease · 3/8 standard · 1/2 almost none"),
            SheetRow(key: "sleeve_length", label: "Sleeve length", inputValue: 24 * millimetresPerInch,
                     note: "Women's approx 23–26, men's approx 27–30"),
            SheetRow(key: "circumference", label: "Sleeve circumference", inputValue: 10 * millimetresPerInch,
                     note: "Womenswear approx 9–10.5, menswear approx 11–13"),
            SheetRow(key: "top_share", label: "Top sleeve share", inputValue: 0.65, kind: .scalar,
                     note: "0.7 standard; 0.65 and 0.6 also used"),

            SheetRow(key: "ah_total", label: "Armhole total", formula: "ah_front + ah_back",
                     note: "Step 4 — front and back armholes added"),
            SheetRow(key: "cap_height", label: "Sleeve cap height", formula: "ah_total / 3",
                     note: "Step 4 — armhole total divided by 3"),
            SheetRow(key: "back_cap", label: "Back sleeve cap length", formula: "ah_back - ease",
                     note: "Step 6 — back armhole less the ease"),
            SheetRow(key: "front_cap", label: "Front sleeve cap length", formula: "ah_front - ease",
                     note: "Step 7 — front armhole less the ease"),
            SheetRow(key: "elbow", label: "Elbow below bicep", formula: "(sleeve_length - cap_height)/2 - 1",
                     note: "Step 5 — halfway bicep to hem, then 1in above"),
            SheetRow(key: "top_sleeve", label: "Top sleeve at hem", formula: "circumference * top_share",
                     note: "Step 18"),
            SheetRow(key: "under_sleeve", label: "Under sleeve at hem", formula: "circumference - top_sleeve",
                     note: "Step 18 — the remainder")
        ], workingUnit: .inch, displayUnit: .inch, precision: .eighth)
    )

    /// Womenswear model measurement form. Every row is blank: it is a sheet to fill in
    /// from the form, not a worked example.
    public static let womensModel = MeasurementTemplate(
        id: "womens-model",
        name: "Model measurements (womenswear)",
        detail: "The full measurement form, blank and ready to fill in.",
        sheet: MeasurementSheet(rows: [
            SheetRow(key: "lps_across_back", label: "Low point shoulder to LPS across back"),
            SheetRow(key: "hps_neck_opening", label: "High point shoulder to HPS (neck opening)"),
            SheetRow(key: "lps_to_cbn", label: "LPS to CBN"),
            SheetRow(key: "lps_to_cfn", label: "LPS to CFN"),
            SheetRow(key: "armscye_front", label: "Armscye to armscye front"),
            SheetRow(key: "armscye_back", label: "Armscye to armscye back"),
            SheetRow(key: "total_bust", label: "Total bust"),
            SheetRow(key: "total_under_bust", label: "Total under bust"),
            SheetRow(key: "bust_point_to_bust_point", label: "Bust point to bust point"),
            SheetRow(key: "hps_to_bust_point", label: "HPS to bust point"),
            SheetRow(key: "lps_to_bp", label: "LPS to BP"),
            SheetRow(key: "hps_to_waist_front", label: "HPS to waist front"),
            SheetRow(key: "hps_to_waist_back", label: "HPS to waist back"),
            SheetRow(key: "total_waist", label: "Total waist"),
            SheetRow(key: "total_high_hip", label: "Total high hip (3in below waist)"),
            SheetRow(key: "total_hip", label: "Total hip (at fullest point)"),
            SheetRow(key: "cfn_to_waist", label: "Center front neck to waist"),
            SheetRow(key: "cfn_to_mid_knee", label: "CFN to mid knee"),
            SheetRow(key: "cfn_to_floor", label: "CFN to floor"),
            SheetRow(key: "cbn_to_waist", label: "Center back neck to waist"),
            SheetRow(key: "cbn_to_mid_knee", label: "CBN to mid knee"),
            SheetRow(key: "cbn_to_floor", label: "CBN to floor"),
            SheetRow(key: "outseam", label: "Side waistline to floor (outseam)"),
            SheetRow(key: "side_waist_to_ankle", label: "Side waistline to ankle"),
            SheetRow(key: "crotch_depth", label: "Crotch depth (from front waistline)"),
            SheetRow(key: "crotch_length", label: "Crotch length from CFW to CBW"),
            SheetRow(key: "inseam", label: "Inseam (from crotch to floor)"),
            SheetRow(key: "lps_to_elbow", label: "LPS to elbow"),
            SheetRow(key: "lps_to_wrist", label: "LPS to wrist"),
            SheetRow(key: "bicep_circumference", label: "Bicep circumference"),
            SheetRow(key: "wrist_circumference", label: "Wrist circumference"),
        ], workingUnit: .inch, displayUnit: .inch, precision: .eighth)
    )

    /// Menswear model measurement form, blank.
    public static let mensModel = MeasurementTemplate(
        id: "mens-model",
        name: "Model measurements (menswear)",
        detail: "The full measurement form, blank and ready to fill in.",
        sheet: MeasurementSheet(rows: [
            SheetRow(key: "lps_across_back", label: "Low point shoulder to LPS across back"),
            SheetRow(key: "hps_neck_opening", label: "High point shoulder to HPS (neck opening)"),
            SheetRow(key: "lps_to_cbn", label: "LPS to CBN"),
            SheetRow(key: "lps_to_cfn", label: "LPS to CFN"),
            SheetRow(key: "armscye_front", label: "Armscye to armscye front"),
            SheetRow(key: "armscye_back", label: "Armscye to armscye back"),
            SheetRow(key: "total_chest", label: "Total chest"),
            SheetRow(key: "waist_above_navel", label: "Total waist above belly button"),
            SheetRow(key: "waist_lower", label: "Total waist at lower waist level"),
            SheetRow(key: "total_hip", label: "Total hip at fullest point"),
            SheetRow(key: "cfn_to_waist", label: "Center front neck to waist"),
            SheetRow(key: "cfn_to_mid_knee", label: "CFN to mid knee"),
            SheetRow(key: "cfn_to_floor", label: "CFN to floor"),
            SheetRow(key: "cbn_to_waist", label: "Center back neck to waist"),
            SheetRow(key: "cbn_to_mid_knee", label: "CBN to mid knee"),
            SheetRow(key: "cbn_to_floor", label: "CBN to floor"),
            SheetRow(key: "outseam", label: "Side waistline to floor (outseam)"),
            SheetRow(key: "side_waist_to_ankle", label: "Side waistline to ankle"),
            SheetRow(key: "crotch_depth", label: "Crotch depth (from front waistline)"),
            SheetRow(key: "crotch_length", label: "Crotch length from CFW to CBW"),
            SheetRow(key: "inseam", label: "Inseam (from crotch to floor)"),
            SheetRow(key: "lps_to_elbow", label: "LPS to elbow"),
            SheetRow(key: "lps_to_wrist", label: "LPS to wrist"),
            SheetRow(key: "bicep_circumference", label: "Bicep circumference"),
            SheetRow(key: "thigh_circumference", label: "Thigh circumference"),
        ], workingUnit: .inch, displayUnit: .inch, precision: .eighth)
    )
}
