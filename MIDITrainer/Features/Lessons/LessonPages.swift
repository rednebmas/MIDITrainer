import PDFKit
import UIKit

/// A lesson's PDF, and small pictures of its pages for the list and the page strip. The page he reads is
/// always drawn from the PDF itself (`LessonCanvas`), never from one of these pictures.
nonisolated final class LessonPages {
    private nonisolated(unsafe) static let thumbnails = NSCache<NSString, UIImage>()

    let document: CGPDFDocument?

    init(url: URL) {
        document = CGPDFDocument(url as CFURL)
    }

    func page(_ number: Int) -> CGPDFPage? {
        document?.page(at: number)
    }

    static func thumbnail(of lesson: LessonSummary, page: Int, width: CGFloat, in store: LessonStore) -> UIImage? {
        let key = "\(lesson.id)/\(lesson.hash)/\(page)/\(Int(width))" as NSString
        if let cached = thumbnails.object(forKey: key) { return cached }
        guard let name = store.bundle(lesson.id)?.pdf,
              let pdfPage = LessonPages(url: store.file(name, ofLesson: lesson.id)).page(page) else { return nil }
        let image = picture(of: pdfPage, width: width)
        thumbnails.setObject(image, forKey: key)
        return image
    }

    private static func picture(of page: CGPDFPage, width: CGFloat) -> UIImage {
        let box = page.getBoxRect(.mediaBox)
        let size = CGSize(width: width, height: width * box.height / box.width)
        return UIGraphicsImageRenderer(size: size).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            LessonPages.draw(page, in: context.cgContext, size: size)
        }
    }

    /// Draws the page as vector to fill `size`, top left at the origin.
    static func draw(_ page: CGPDFPage, in context: CGContext, size: CGSize) {
        let box = page.getBoxRect(.mediaBox)
        context.saveGState()
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: size.width / box.width, y: -size.height / box.height)
        context.translateBy(x: -box.minX, y: -box.minY)
        context.drawPDFPage(page)
        context.restoreGState()
    }
}
