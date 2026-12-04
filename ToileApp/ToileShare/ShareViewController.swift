import UIKit
import UniformTypeIdentifiers
import ToileCore

/// "Toile" in the share sheet. Takes what you shared (a page, a video link, a PDF,
/// a picture), leaves it in the folder Toile and this extension both reach, says
/// so, and gets out of the way. Toile files it into its Inbox the next time it
/// opens.
final class ShareViewController: UIViewController {

    private let card = UIView()
    private let label = UILabel()
    private let icon = UIImageView()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.black.withAlphaComponent(0.15)
        buildCard()
        Task { await collect() }
    }

    private func buildCard() {
        card.backgroundColor = .secondarySystemBackground
        card.layer.cornerRadius = 20
        card.translatesAutoresizingMaskIntoConstraints = false
        icon.image = UIImage(systemName: "tray.and.arrow.down.fill")
        icon.tintColor = .systemBlue
        icon.contentMode = .scaleAspectFit
        label.text = "Saving to Toile…"
        label.font = .preferredFont(forTextStyle: .headline)
        label.textAlignment = .center
        let stack = UIStackView(arrangedSubviews: [icon, label])
        stack.axis = .vertical
        stack.spacing = 10
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        view.addSubview(card)
        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            card.widthAnchor.constraint(equalToConstant: 220),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 22),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -22),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            icon.heightAnchor.constraint(equalToConstant: 34),
        ])
    }

    private func collect() async {
        guard let folder = SharedInbox.folder() else { return finish(saved: 0) }
        var saved = 0
        for item in (extensionContext?.inputItems as? [NSExtensionItem]) ?? [] {
            // The page's title, when the sharing app gives one (Safari does).
            let title = item.attributedContentText?.string ?? item.attributedTitle?.string
            for provider in item.attachments ?? [] {
                if await take(provider, title: title, into: folder) { saved += 1 }
            }
        }
        finish(saved: saved)
    }

    /// One shared thing. Files first (a PDF, a picture), then web addresses, then
    /// text that is nothing but an address.
    private func take(_ provider: NSItemProvider, title: String?, into folder: URL) async -> Bool {
        for type in [UTType.pdf, .image, .movie] where provider.hasItemConformingToTypeIdentifier(type.identifier) {
            if await copyFile(provider, type: type, into: folder) { return true }
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
           let url = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL {
            if url.isFileURL {
                return (try? SharedInbox.add(file: url, in: folder)) != nil
            }
            return (try? SharedInbox.add(link: url, title: title, in: folder)) != nil
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
           let text = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String,
           let url = LinkDetection.normalizedURL(from: text) ?? firstLink(in: text) {
            return (try? SharedInbox.add(link: url, title: title, in: folder)) != nil
        }
        return false
    }

    private func copyFile(_ provider: NSItemProvider, type: UTType, into folder: URL) async -> Bool {
        await withCheckedContinuation { continuation in
            // The file only exists until this callback returns, so it is copied here.
            _ = provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, _ in
                guard let url else { return continuation.resume(returning: false) }
                continuation.resume(returning: (try? SharedInbox.add(file: url, in: folder)) != nil)
            }
        }
    }

    private func firstLink(in text: String) -> URL? {
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        return detector?.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))?.url
    }

    @MainActor
    private func finish(saved: Int) {
        label.text = saved > 0 ? "Saved to Toile’s Inbox" : "Nothing Toile can keep here"
        icon.image = UIImage(systemName: saved > 0 ? "checkmark.circle.fill" : "exclamationmark.circle")
        icon.tintColor = saved > 0 ? .systemGreen : .systemOrange
        Task {
            try? await Task.sleep(for: .milliseconds(saved > 0 ? 700 : 1400))
            extensionContext?.completeRequest(returningItems: nil)
        }
    }
}
