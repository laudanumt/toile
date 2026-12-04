import Foundation

/// A measurement that means the same thing wherever it appears.
///
/// Forms spell the same measurement several ways — "AH Front", "Armscye to armscye
/// front", "front armhole" are one number. Giving each a canonical identity means a
/// draft can take the client's measurement without anyone pointing one at the other.
public struct StandardMeasurement: Identifiable, Hashable, Sendable {
    public let id: String
    public let label: String
    /// Other spellings seen on paper forms, matched case-insensitively.
    public let aliases: [String]
    public let group: String

    public init(id: String, label: String, aliases: [String] = [], group: String) {
        self.id = id; self.label = label; self.aliases = aliases; self.group = group
    }
}

public enum StandardMeasurements {

    public static let all: [StandardMeasurement] = [
        // Armholes — the ones a sleeve is drafted from.
        .init(id: "front_armhole", label: "Front armhole",
              aliases: ["ah front", "ah_front", "armscye to armscye front", "armscye front", "front ah"],
              group: "Armhole"),
        .init(id: "back_armhole", label: "Back armhole",
              aliases: ["ah back", "ah_back", "armscye to armscye back", "armscye back", "back ah"],
              group: "Armhole"),

        // Girths.
        .init(id: "total_bust", label: "Total bust", aliases: ["bust"], group: "Girth"),
        .init(id: "total_chest", label: "Total chest", aliases: ["chest"], group: "Girth"),
        .init(id: "total_under_bust", label: "Total under bust", aliases: ["under bust"], group: "Girth"),
        .init(id: "total_waist", label: "Total waist", aliases: ["waist"], group: "Girth"),
        .init(id: "waist_above_navel", label: "Total waist above belly button", group: "Girth"),
        .init(id: "waist_lower", label: "Total waist at lower waist level", group: "Girth"),
        .init(id: "total_high_hip", label: "Total high hip", aliases: ["total high hip (3in below waist)", "high hip"], group: "Girth"),
        .init(id: "total_hip", label: "Total hip", aliases: ["total hip (at fullest point)", "total hip at fullest point", "hip"], group: "Girth"),
        .init(id: "bicep_circumference", label: "Bicep circumference", aliases: ["bicep"], group: "Girth"),
        .init(id: "wrist_circumference", label: "Wrist circumference", aliases: ["wrist"], group: "Girth"),
        .init(id: "thigh_circumference", label: "Thigh circumference", aliases: ["thigh", "thight circumfrence"], group: "Girth"),

        // Shoulder and neck.
        .init(id: "lps_across_back", label: "Low point shoulder to LPS across back", group: "Shoulder"),
        .init(id: "hps_neck_opening", label: "High point shoulder to HPS", aliases: ["high point shoulder to hps (neck opening)", "neck opening"], group: "Shoulder"),
        .init(id: "lps_to_cbn", label: "LPS to CBN", group: "Shoulder"),
        .init(id: "lps_to_cfn", label: "LPS to CFN", group: "Shoulder"),

        // Bust points.
        .init(id: "bust_point_to_bust_point", label: "Bust point to bust point", group: "Bust"),
        .init(id: "hps_to_bust_point", label: "HPS to bust point", group: "Bust"),
        .init(id: "lps_to_bp", label: "LPS to BP", group: "Bust"),

        // Lengths.
        .init(id: "hps_to_waist_front", label: "HPS to waist front", group: "Length"),
        .init(id: "hps_to_waist_back", label: "HPS to waist back", group: "Length"),
        .init(id: "cfn_to_waist", label: "Center front neck to waist", group: "Length"),
        .init(id: "cfn_to_mid_knee", label: "CFN to mid knee", group: "Length"),
        .init(id: "cfn_to_floor", label: "CFN to floor", group: "Length"),
        .init(id: "cbn_to_waist", label: "Center back neck to waist", group: "Length"),
        .init(id: "cbn_to_mid_knee", label: "CBN to mid knee", group: "Length"),
        .init(id: "cbn_to_floor", label: "CBN to floor", group: "Length"),
        .init(id: "outseam", label: "Side waistline to floor (outseam)", aliases: ["outseam"], group: "Length"),
        .init(id: "side_waist_to_ankle", label: "Side waistline to ankle", group: "Length"),
        .init(id: "crotch_depth", label: "Crotch depth", aliases: ["crotch depth (from front waistline)"], group: "Length"),
        .init(id: "crotch_length", label: "Crotch length", aliases: ["crotch length from cfw to cbw"], group: "Length"),
        .init(id: "inseam", label: "Inseam", aliases: ["inseam (from crotch to floor)"], group: "Length"),

        // Arm.
        .init(id: "lps_to_elbow", label: "LPS to elbow", group: "Arm"),
        .init(id: "lps_to_wrist", label: "LPS to wrist", group: "Arm"),
        .init(id: "sleeve_length", label: "Sleeve length", group: "Arm"),
        .init(id: "sleeve_circumference", label: "Sleeve circumference", group: "Arm")
    ]

    /// The shorthand a pattern cutter writes by hand. Teaching the app these once is
    /// what lets "CB" find the centre-back rows and "center back" find the ones the
    /// form spelled "CBN" — rather than adding two spellings of every single row.
    /// Longer ones come first so CBN is read as centre back neck, not CB followed by N.
    public static let abbreviations: [(short: String, long: String)] = [
        ("cbn", "center back neck"),
        ("cfn", "center front neck"),
        ("hps", "high point shoulder"),
        ("lps", "low point shoulder"),
        ("bp", "bust point"),
        ("ah", "armhole"),
        ("cb", "center back"),
        ("cf", "center front")
    ]

    /// "CB to waist" becomes "center back to waist". Whole words only, so a word that
    /// merely contains the letters is left alone.
    public static func expand(_ text: String) -> String {
        var out = text.lowercased()
        for pair in abbreviations {
            out = out.replacingOccurrences(of: "\\b\(pair.short)\\b",
                                           with: pair.long,
                                           options: [.regularExpression])
        }
        return out
    }

    private static let lookup: [String: StandardMeasurement] = {
        var table: [String: StandardMeasurement] = [:]
        for item in all {
            for spelling in [item.id, item.label] + item.aliases {
                table[spelling.lowercased()] = item
                // The written-out form too, so a row typed "CB neck to waist" lands
                // on the same standard as one typed "CBN to waist".
                table[expand(spelling)] = item
            }
        }
        return table
    }()

    /// Matches an id, a label, any known spelling from a paper form, or the same
    /// thing written with abbreviations.
    public static func find(_ name: String) -> StandardMeasurement? {
        let needle = name.trimmingCharacters(in: .whitespaces).lowercased()
        return lookup[needle] ?? lookup[expand(needle)]
    }

    /// Everything matching what has been typed so far, in catalogue order. Matching
    /// runs on both the written-out and the abbreviated form of each side, so it does
    /// not matter which way round the person and the form happen to spell it.
    public static func search(_ query: String) -> [StandardMeasurement] {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !needle.isEmpty else { return all }
        let expanded = expand(needle)
        return all.filter { item in
            let haystack = ([item.label, item.id] + item.aliases)
                .flatMap { [$0.lowercased(), expand($0)] }
            return haystack.contains { $0.contains(needle) || $0.contains(expanded) }
        }
    }

    public static func label(for id: String) -> String? {
        all.first { $0.id == id }?.label
    }

    public static var grouped: [(group: String, items: [StandardMeasurement])] {
        grouped(all)
    }

    /// The same grouping for a filtered list, so a search keeps its headings.
    public static func grouped(_ items: [StandardMeasurement]) -> [(group: String, items: [StandardMeasurement])] {
        var order: [String] = []
        var buckets: [String: [StandardMeasurement]] = [:]
        for item in items {
            if buckets[item.group] == nil { order.append(item.group) }
            buckets[item.group, default: []].append(item)
        }
        return order.map { ($0, buckets[$0] ?? []) }
    }
}
