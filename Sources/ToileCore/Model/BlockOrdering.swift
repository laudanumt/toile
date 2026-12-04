import Foundation

/// Reordering, inserting and removing blocks, expressed as operations on a list of
/// identifiers. Kept separate from the stored model so the rules can be tested without
/// a database, and so a reorder is one well-defined transformation rather than a set of
/// ad-hoc index fiddles scattered through the editor.
public enum BlockOrdering {

    /// Moves one item by `delta` places. Moving past either end clamps rather than
    /// wrapping: dragging the first block up should do nothing, not send it to the end.
    public static func move(_ ids: [UUID], id: UUID, by delta: Int) -> [UUID] {
        guard let from = ids.firstIndex(of: id), delta != 0 else { return ids }
        let to = min(max(from + delta, 0), ids.count - 1)
        guard to != from else { return ids }
        var out = ids
        let item = out.remove(at: from)
        out.insert(item, at: to)
        return out
    }

    /// Moves an item to an absolute position, clamped into range.
    public static func move(_ ids: [UUID], id: UUID, to index: Int) -> [UUID] {
        guard let from = ids.firstIndex(of: id) else { return ids }
        let to = min(max(index, 0), ids.count - 1)
        guard to != from else { return ids }
        var out = ids
        let item = out.remove(at: from)
        out.insert(item, at: to)
        return out
    }

    /// Inserts after the given id; a nil `after` puts it at the very top, and an id that
    /// is not present appends, so a stale selection cannot lose the new block.
    public static func insert(_ ids: [UUID], newID: UUID, after: UUID?) -> [UUID] {
        var out = ids
        guard let after else {
            out.insert(newID, at: 0)
            return out
        }
        guard let index = ids.firstIndex(of: after) else {
            out.append(newID)
            return out
        }
        out.insert(newID, at: index + 1)
        return out
    }

    public static func remove(_ ids: [UUID], id: UUID) -> [UUID] {
        ids.filter { $0 != id }
    }

    /// SwiftUI's own move gesture hands back an IndexSet and a destination, which uses
    /// "before this index" semantics rather than "at this index".
    ///
    /// Written out rather than calling Array.move(fromOffsets:toOffset:), which is a
    /// SwiftUI extension: this module stays free of UI frameworks so it keeps linking
    /// anywhere, tests included.
    public static func move(_ ids: [UUID], fromOffsets source: IndexSet, toOffset destination: Int) -> [UUID] {
        let indices = source.sorted()
        guard let last = indices.last, last < ids.count else { return ids }

        var out = ids
        let moving = indices.map { ids[$0] }
        // Removing shifts everything after it, so the destination moves left by however
        // many removed items sat before it.
        let removedBefore = indices.filter { $0 < destination }.count
        for index in indices.reversed() { out.remove(at: index) }
        let insertionPoint = min(max(destination - removedBefore, 0), out.count)
        out.insert(contentsOf: moving, at: insertionPoint)
        return out
    }

    /// Position numbers for a list of ids, so the stored `order` values stay 0,1,2…
    /// with no gaps after any number of edits.
    public static func positions(for ids: [UUID]) -> [UUID: Int] {
        var out: [UUID: Int] = [:]
        for (index, id) in ids.enumerated() { out[id] = index }
        return out
    }
}
