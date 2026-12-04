import Foundation

/// Hashtags for handouts.
///
/// Every tag is kept in one spelling, so "Draping", "#draping" and "draping " are
/// the same tag rather than three. Spaces become hyphens ("week 6" is "week-6"),
/// because a tag is one word you can type after a # in search.
public enum Tags {

    public static func normalize(_ raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasPrefix("#") { text.removeFirst() }
        let words = text.lowercased().split(whereSeparator: { $0.isWhitespace })
        let tag = words.joined(separator: "-")
        return tag.isEmpty ? nil : tag
    }

    /// Adds one or several, typed as "draping, sleeves". Keeps the order they were
    /// added in and never doubles one up.
    public static func adding(_ raw: String, to tags: [String]) -> [String] {
        var out = tags
        for piece in raw.split(separator: ",") {
            if let tag = normalize(String(piece)), !out.contains(tag) { out.append(tag) }
        }
        return out
    }

    public static func removing(_ tag: String, from tags: [String]) -> [String] {
        tags.filter { $0 != tag }
    }

    /// A search typed as "#draping" means that tag exactly, not any text that
    /// happens to contain the letters.
    public static func tagQuery(_ search: String) -> String? {
        let trimmed = search.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("#") else { return nil }
        return normalize(trimmed)
    }

    /// Every tag in use, most used first, so the ones you reach for are at the top.
    public static func inUse(_ lists: [[String]]) -> [String] {
        var counts: [String: Int] = [:]
        for list in lists { for tag in list { counts[tag, default: 0] += 1 } }
        return counts.keys.sorted { (counts[$0]!, $1) > (counts[$1]!, $0) }
    }
}

public extension Handout {

    func addTags(_ raw: String) {
        let updated = Tags.adding(raw, to: tags)
        guard updated != tags else { return }
        tags = updated
        reindex()
    }

    func removeTag(_ tag: String) {
        let updated = Tags.removing(tag, from: tags)
        guard updated != tags else { return }
        tags = updated
        reindex()
    }

    /// The old one-line "course or module" becomes a tag, once, so nothing typed
    /// there is lost when the field goes.
    func adoptCourseAsTag() {
        guard let course = courseName else { return }
        courseName = nil
        tags = Tags.adding(course, to: tags)
        reindex()
    }
}
