import Foundation
import UniformTypeIdentifiers

public enum StorageError: Error, LocalizedError {
    case iCloudUnavailable
    case originalsAreReadOnly(String)
    case sourceUnreadable(URL)
    case downloadTimedOut(String)
    case notFound(String)

    public var errorDescription: String? {
        switch self {
        case .iCloudUnavailable:
            return "iCloud Drive is not available. Sign in to iCloud and turn on iCloud Drive."
        case .originalsAreReadOnly(let path):
            return "“\(path)” is in Originals, which is never written to. Save a copy instead."
        case .sourceUnreadable(let url):
            return "Could not read “\(url.lastPathComponent)”."
        case .downloadTimedOut(let path):
            return "“\(path)” is still downloading from iCloud."
        case .notFound(let path):
            return "“\(path)” is missing from the library."
        }
    }
}

/// The library's folder layout inside iCloud Drive.
///
/// Originals/ holds every file brought in, byte for byte, and is never written to
/// again. That is what makes deleting the file you imported from safe: this copy is
/// not the same file, and nothing in the app can touch it.
public struct LibraryStore {

    public static let folderName = "Toile"
    public static let originalsFolder = "Originals"
    public static let mediaFolder = "Media"
    public static let exportsFolder = "Exports"

    public let root: URL
    public let isUsingiCloud: Bool

    private let fm = FileManager.default

    /// - Parameter ubiquityContainerIdentifier: pass nil to use the app's default
    ///   container, as declared in its iCloud entitlement.
    public init(ubiquityContainerIdentifier: String? = nil, allowLocalFallback: Bool = true) throws {
        if let container = FileManager.default.url(forUbiquityContainerIdentifier: ubiquityContainerIdentifier) {
            // "Documents" is the part of the container the Files app shows, so the
            // folder is visible and rescuable without the app.
            self.root = container.appendingPathComponent("Documents", isDirectory: true)
            self.isUsingiCloud = true
        } else if allowLocalFallback {
            let support = try FileManager.default.url(for: .applicationSupportDirectory,
                                                      in: .userDomainMask,
                                                      appropriateFor: nil, create: true)
            self.root = support.appendingPathComponent(Self.folderName, isDirectory: true)
            self.isUsingiCloud = false
        } else {
            throw StorageError.iCloudUnavailable
        }
        try createFoldersIfNeeded()
    }

    /// Points the library at an explicit folder. Used by tests and by anyone who
    /// wants the library somewhere other than iCloud.
    public init(root: URL, isUsingiCloud: Bool = false) throws {
        self.root = root
        self.isUsingiCloud = isUsingiCloud
        try createFoldersIfNeeded()
    }

    public var originalsURL: URL { root.appendingPathComponent(Self.originalsFolder, isDirectory: true) }
    public var mediaURL: URL { root.appendingPathComponent(Self.mediaFolder, isDirectory: true) }
    public var exportsURL: URL { root.appendingPathComponent(Self.exportsFolder, isDirectory: true) }

    public func createFoldersIfNeeded() throws {
        for url in [root, originalsURL, mediaURL, exportsURL] {
            if !fm.fileExists(atPath: url.path) {
                try fm.createDirectory(at: url, withIntermediateDirectories: true)
            }
        }
    }

    public func url(forRelativePath path: String) -> URL {
        root.appendingPathComponent(path)
    }

    public func relativePath(for url: URL) -> String? {
        let rootPath = root.standardizedFileURL.path
        let full = url.standardizedFileURL.path
        guard full.hasPrefix(rootPath) else { return nil }
        return String(full.dropFirst(rootPath.count)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    /// Enforced in code rather than by file permissions: nothing in the app may write
    /// into Originals, so the rule cannot be forgotten at a call site.
    public func assertWritable(_ relativePath: String) throws {
        let normalised = relativePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if normalised == Self.originalsFolder || normalised.hasPrefix(Self.originalsFolder + "/") {
            throw StorageError.originalsAreReadOnly(relativePath)
        }
    }

    // MARK: importing

    /// Copies a file into Originals and returns what the Asset record needs.
    /// The source is only ever read, never moved, so the file you imported from stays
    /// exactly where it was.
    @discardableResult
    public func importFile(at source: URL, preferredName: String? = nil) throws -> ImportedFile {
        guard fm.isReadableFile(atPath: source.path) else { throw StorageError.sourceUnreadable(source) }

        let now = Date()
        let calendar = Calendar(identifier: .gregorian)
        let year = String(calendar.component(.year, from: now))
        let month = String(format: "%02d", calendar.component(.month, from: now))

        let folder = originalsURL
            .appendingPathComponent(year, isDirectory: true)
            .appendingPathComponent(month, isDirectory: true)
        if !fm.fileExists(atPath: folder.path) {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        }

        let originalName = preferredName ?? source.lastPathComponent
        let safeName = Self.sanitize(originalName)
        // A short unique prefix means two files of the same name never collide and no
        // existing file is ever overwritten.
        let unique = String(UUID().uuidString.prefix(8))
        let destination = folder.appendingPathComponent("\(unique)-\(safeName)")

        try fm.copyItem(at: source, to: destination)

        let size = (try? destination.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        let type = UTType(filenameExtension: destination.pathExtension)

        return ImportedFile(
            relativePath: relativePath(for: destination) ?? destination.lastPathComponent,
            originalFilename: originalName,
            kind: Self.assetKind(for: type),
            contentType: type?.identifier,
            byteSize: size
        )
    }

    public struct ImportedFile: Sendable {
        public let relativePath: String
        public let originalFilename: String
        public let kind: AssetKind
        public let contentType: String?
        public let byteSize: Int
    }

    public static func sanitize(_ name: String) -> String {
        let bad = CharacterSet(charactersIn: "/\\:*?\"<>|")
        let cleaned = name.components(separatedBy: bad).joined(separator: "-")
        let trimmed = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "file" : String(trimmed.prefix(120))
    }

    public static func assetKind(for type: UTType?) -> AssetKind {
        guard let type else { return .other }
        if type.conforms(to: .pdf) { return .pdf }
        if type.conforms(to: .movie) || type.conforms(to: .video) { return .video }
        if type.conforms(to: .image) { return .image }
        if type.conforms(to: .audio) { return .audio }
        if type.identifier == "org.openxmlformats.wordprocessingml.document"
            || type.identifier == "com.microsoft.word.doc"
            || type.conforms(to: .rtf) { return .word }
        return .other
    }

    // MARK: on-demand download

    /// Whether a file's contents are on this device yet. Videos stay in the cloud
    /// until opened, so this is false for most of them most of the time.
    public func isDownloaded(_ relativePath: String) -> Bool {
        let url = url(forRelativePath: relativePath)
        guard isUsingiCloud else { return fm.fileExists(atPath: url.path) }
        let values = try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey])
        guard let status = values?.ubiquitousItemDownloadingStatus else {
            return fm.fileExists(atPath: url.path)
        }
        return status == .current || status == .downloaded
    }

    /// Pulls a file down from iCloud and waits for it, so a video can be played or a
    /// PDF opened on a device that has never held it.
    public func ensureDownloaded(_ relativePath: String, timeout: TimeInterval = 120) async throws {
        let url = url(forRelativePath: relativePath)
        guard isUsingiCloud else {
            guard fm.fileExists(atPath: url.path) else { throw StorageError.notFound(relativePath) }
            return
        }
        if isDownloaded(relativePath) { return }
        try fm.startDownloadingUbiquitousItem(at: url)

        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if isDownloaded(relativePath) { return }
            try await Task.sleep(nanoseconds: 400_000_000)
        }
        throw StorageError.downloadTimedOut(relativePath)
    }

    // A download-percentage reading used to live here. The key it relied on,
    // ubiquitousItemPercentDownloadedKey, exists on iOS but not on macOS, and nothing
    // called it. Doing it properly on both platforms needs an NSMetadataQuery watching
    // the file, which is worth adding only when there is a progress bar to feed.

    /// Frees local space without losing the file: it stays in iCloud.
    public func evictLocalCopy(_ relativePath: String) throws {
        let url = url(forRelativePath: relativePath)
        guard isUsingiCloud else { return }
        try fm.evictUbiquitousItem(at: url)
    }

    // MARK: writing derived files

    /// Writes a file the app produced, refusing any path inside Originals.
    @discardableResult
    public func write(_ data: Data, toRelativePath relativePath: String) throws -> URL {
        try assertWritable(relativePath)
        let url = url(forRelativePath: relativePath)
        let folder = url.deletingLastPathComponent()
        if !fm.fileExists(atPath: folder.path) {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        try data.write(to: url, options: .atomic)
        return url
    }

    public func exportURL(forName name: String) -> URL {
        exportsURL.appendingPathComponent(Self.sanitize(name))
    }
}
