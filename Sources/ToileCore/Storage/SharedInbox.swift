import Foundation

/// The hand-off between the share sheet and the app.
///
/// Sharing to Toile from Safari, YouTube, Files or Mail runs a small extension that
/// cannot open the library itself, so it leaves what was shared in a folder both of
/// them can reach (an App Group). The app empties that folder into its Inbox the
/// next time it comes to the front.
public enum SharedInbox {

    public static let appGroup = "group.com.tatul.toile"

    public struct Entry: Codable, Equatable, Sendable, Identifiable {
        public enum Kind: String, Codable, Sendable { case link, file }
        public var id: UUID = UUID()
        public var kind: Kind
        /// For a link: the address.
        public var url: String?
        /// The title the sharing app gave, if any. The page's own headline is
        /// fetched later and preferred.
        public var title: String?
        /// For a file: its name inside the entry's folder.
        public var fileName: String?
        public var sharedAt: Date = Date()
    }

    /// The shared folder, or nil where there is no App Group (the Mac app, tests).
    public static func folder() -> URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appendingPathComponent("Inbox", isDirectory: true)
    }

    /// Leaves a link for the app to pick up.
    public static func add(link: URL, title: String?, in folder: URL) throws {
        let entry = Entry(kind: .link, url: link.absoluteString,
                          title: title?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty)
        try write(entry, in: folder)
    }

    /// Copies a file (a PDF, a picture) in for the app to pick up.
    public static func add(file: URL, in folder: URL) throws {
        var entry = Entry(kind: .file)
        entry.fileName = file.lastPathComponent
        let dir = folder.appendingPathComponent(entry.id.uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: file, to: dir.appendingPathComponent(file.lastPathComponent))
        try write(entry, in: folder)
    }

    /// Everything waiting, oldest first, with the file each one carries.
    public static func pending(in folder: URL) -> [(entry: Entry, file: URL?)] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }
            .compactMap { url -> (Entry, URL?)? in
                guard let data = try? Data(contentsOf: url),
                      let entry = try? JSONDecoder().decode(Entry.self, from: data) else { return nil }
                let file = entry.fileName.map {
                    folder.appendingPathComponent(entry.id.uuidString, isDirectory: true).appendingPathComponent($0)
                }
                return (entry, file)
            }
            .sorted { $0.0.sharedAt < $1.0.sharedAt }
    }

    /// Clears an entry once the app has taken it in.
    public static func remove(_ entry: Entry, in folder: URL) {
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(entry.id.uuidString + ".json"))
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(entry.id.uuidString, isDirectory: true))
    }

    private static func write(_ entry: Entry, in folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(entry)
        // Written last and atomically, so the app never reads half an entry.
        try data.write(to: folder.appendingPathComponent(entry.id.uuidString + ".json"), options: .atomic)
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
