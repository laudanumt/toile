import Foundation

/// Working out whether what someone pasted is a web address, and giving it a readable
/// name. Pure, so the rules are testable rather than guessed at in a view.
public enum LinkDetection {

    /// True when the whole string is one web address and nothing else. Deliberately
    /// strict: a sentence that happens to mention a site is prose, not a link.
    public static func isSingleURL(_ text: String) -> Bool {
        normalizedURL(from: text) != nil
    }

    /// Turns pasted text into a URL, adding https:// when the scheme was left off.
    /// Returns nil when the text is not a bare address.
    public static func normalizedURL(from text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(" "), !trimmed.contains("\n") else { return nil }

        let candidate: String
        if trimmed.lowercased().hasPrefix("http://") || trimmed.lowercased().hasPrefix("https://") {
            candidate = trimmed
        } else if trimmed.contains(".") && !trimmed.hasPrefix(".") && !trimmed.hasSuffix(".") {
            candidate = "https://" + trimmed
        } else {
            return nil
        }

        guard let url = URL(string: candidate),
              let host = url.host(), host.contains("."),
              !host.hasSuffix(".") else { return nil }
        return url
    }

    /// A short, human name for a link, used as its title until something better exists.
    public static func suggestedTitle(for url: URL) -> String {
        if let id = youTubeVideoID(in: url) { return "YouTube video (\(id))" }
        let host = (url.host() ?? "link").replacingOccurrences(of: "www.", with: "")
        let path = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        guard let last = path.last else { return host }
        let cleaned = (last as NSString).deletingPathExtension
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
        return cleaned.isEmpty ? host : "\(cleaned) — \(host)"
    }

    /// Whether a link is something to watch rather than something to read, so it lands
    /// in the right place without the person having to say.
    public static func looksLikeVideo(_ url: URL) -> Bool {
        let host = (url.host() ?? "").lowercased()
        if host.contains("youtube.") || host.contains("youtu.be") { return true }
        if host.contains("vimeo.") { return true }
        let ext = url.pathExtension.lowercased()
        return ["mp4", "mov", "m4v", "webm"].contains(ext)
    }

    /// The address of a player that can be shown inside the app.
    ///
    /// This is each service's own embed player, which is the supported way to show
    /// someone else's video. Nothing here tries to reach the underlying file.
    public static func embedURL(for url: URL) -> URL? {
        if let id = youTubeVideoID(in: url) {
            // modestbranding and rel=0 keep the frame from turning into a feed of
            // other people's videos when the clip ends.
            return URL(string: "https://www.youtube.com/embed/\(id)?rel=0&modestbranding=1&playsinline=1&origin=\(embedOrigin)")
        }
        if let id = vimeoVideoID(in: url) {
            return URL(string: "https://player.vimeo.com/video/\(id)")
        }
        return nil
    }

    public static func isEmbeddable(_ url: URL) -> Bool { embedURL(for: url) != nil }

    /// Where the app says its players are shown. YouTube refuses to play an embed
    /// that arrives with no referring page ("Error 153"), and a web view loading the
    /// player directly sends none, so every player is wrapped in a small page that
    /// lives at this address.
    public static let embedOrigin = "https://com.tatul.toile"

    /// A page holding one player, filling the frame, for a web view to load with
    /// `embedOrigin` as its address.
    public static func embedPage(for embedURL: URL) -> String {
        let src = embedURL.absoluteString.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "\"", with: "&quot;")
        return """
        <!DOCTYPE html><html><head>
        <meta name="viewport" content="width=device-width,initial-scale=1">
        <meta name="referrer" content="strict-origin-when-cross-origin">
        <style>html,body{margin:0;height:100%;background:transparent}
        iframe{position:absolute;inset:0;width:100%;height:100%;border:0}</style>
        </head><body>
        <iframe src="\(src)" referrerpolicy="strict-origin-when-cross-origin"
          allow="autoplay; encrypted-media; picture-in-picture; fullscreen"
          allowfullscreen></iframe>
        </body></html>
        """
    }

    public static func vimeoVideoID(in url: URL) -> String? {
        guard (url.host() ?? "").lowercased().contains("vimeo.") else { return nil }
        let digits = url.pathComponents.first { $0.allSatisfy(\.isNumber) && !$0.isEmpty }
        return digits
    }

    /// The video id of a YouTube link, in either of its two shapes.
    public static func youTubeVideoID(in url: URL) -> String? {
        let host = (url.host() ?? "").lowercased()
        if host.contains("youtu.be") {
            let id = url.pathComponents.filter { $0 != "/" }.first
            return (id?.isEmpty == false) ? id : nil
        }
        guard host.contains("youtube.") else { return nil }
        // Shorts and /embed/ links carry the id in the path instead of a query.
        let parts = url.pathComponents.filter { $0 != "/" }
        if let marker = parts.firstIndex(where: { $0 == "shorts" || $0 == "embed" || $0 == "live" }),
           parts.indices.contains(marker + 1) {
            return parts[marker + 1]
        }
        guard let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
        return items.first(where: { $0.name == "v" })?.value
    }
}
