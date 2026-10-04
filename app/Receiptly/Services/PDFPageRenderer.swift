import UIKit
import PDFKit

enum PDFPageRenderer {
    /// PDF'in ilk sayfasını OCR için görsele çevirir. Bozuk ya da parolalı PDF'te nil döner.
    @concurrent
    static func firstPageImage(from data: Data, maxSide: CGFloat = 3000) async -> UIImage? {
        guard let document = PDFDocument(data: data), !document.isLocked,
              let page = document.page(at: 0) else { return nil }
        let bounds = page.bounds(for: .mediaBox)
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let scale = maxSide / max(bounds.width, bounds.height)
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        return page.thumbnail(of: size, for: .mediaBox)
    }
}
