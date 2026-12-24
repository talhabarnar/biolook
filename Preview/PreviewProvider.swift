import Cocoa
import QuickLookUI
import UniformTypeIdentifiers

/// Quick Look (spacebar) preview for bioinformatics files.
class PreviewProvider: QLPreviewProvider, QLPreviewingController {
    func providePreview(for request: QLFilePreviewRequest) async throws -> QLPreviewReply {
        let html = Renderer.render(url: request.fileURL)
        return QLPreviewReply(dataOfContentType: .html, contentSize: CGSize(width: 1000, height: 760)) { _ in
            Data(html.utf8)
        }
    }
}
