import SwiftUI
import PDFKit
#if os(macOS)
import AppKit
#endif

/// One PDF, shown inside Toile: pages scroll continuously and fit the width.
/// Every place that shows a PDF uses this, so they all behave the same.
public struct PDFKitView: View {
    let url: URL
    public init(url: URL) { self.url = url }
    public var body: some View { Representable(url: url) }

    #if os(macOS)
    struct Representable: NSViewRepresentable {
        let url: URL
        func makeNSView(context: Context) -> PDFView { PDFKitView.make() }
        func updateNSView(_ view: PDFView, context: Context) { PDFKitView.load(url, into: view) }
    }
    #else
    struct Representable: UIViewRepresentable {
        let url: URL
        func makeUIView(context: Context) -> PDFView { PDFKitView.make() }
        func updateUIView(_ view: PDFView, context: Context) { PDFKitView.load(url, into: view) }
    }
    #endif

    static func make() -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        return view
    }

    static func load(_ url: URL, into view: PDFView) {
        guard view.document?.documentURL != url else { return }
        view.document = PDFDocument(url: url)
        view.autoScales = true
    }
}

/// The PDF viewer as a screen of its own, with Done, Share and, on the Mac,
/// "Open in Preview", so the old way out is still one click away.
public struct PDFViewerScreen: View {
    let url: URL
    let title: String
    @Environment(\.dismiss) private var dismiss

    public init(url: URL, title: String) {
        self.url = url
        self.title = title
    }

    public var body: some View {
        NavigationStack {
            PDFKitView(url: url)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(title)
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        ShareLink(item: url)
                    }
                    #if os(macOS)
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            NSWorkspace.shared.open(url)
                        } label: {
                            Label("Open in Preview", systemImage: "arrow.up.forward.app")
                        }
                        .help("Open in Preview")
                    }
                    #endif
                }
        }
        #if os(macOS)
        .frame(minWidth: 640, idealWidth: 820, minHeight: 600, idealHeight: 900)
        #endif
    }
}

/// A PDF to show in the app's own viewer.
public struct PDFToShow: Identifiable {
    public let url: URL
    public let title: String
    public var id: URL { url }
    public init(url: URL, title: String) {
        self.url = url
        self.title = title
    }
}

extension View {
    /// Shows the PDF in Toile's viewer while `pdf` is set: full screen on iPhone
    /// and iPad (a document reads best edge to edge), a large sheet on the Mac.
    public func pdfViewer(_ pdf: Binding<PDFToShow?>) -> some View {
        #if os(iOS)
        fullScreenCover(item: pdf) { PDFViewerScreen(url: $0.url, title: $0.title) }
        #else
        sheet(item: pdf) { PDFViewerScreen(url: $0.url, title: $0.title) }
        #endif
    }
}
