import PDFKit
import UIKit

/// A lesson's PDF, and small pictures of its pages for the list and the page strip. The page he reads is
/// always drawn from the PDF itself (`LessonCanvas`), never from one of these pictures.
nonisolated final class LessonPages {
    private nonisolated(unsafe) static let thumbnails = NSCache<NSString, UIImage>()

    let document: CGPDFDocument?
    /// The PDF of each other voicing, by its name in the bundle.
    private let voicings: [String: CGPDFDocument]

    init(url: URL, voicings: [String: URL] = [:]) {
        document = CGPDFDocument(url as CFURL)
        self.voicings = voicings.compactMapValues { CGPDFDocument($0 as CFURL) }
    }

    /// The lesson's PDF and its voicings' PDFs, found with `file`.
    convenience init(lesson: LessonBundle, file: (String) -> URL) {
        self.init(url: file(lesson.pdf), voicings: Dictionary(uniqueKeysWithValues: lesson.voicingPDFs.map { ($0, file($0)) }))
    }

    func page(_ number: Int) -> CGPDFPage? {
        document?.page(at: number)
    }

    /// Page `number` of the voicing PDF named `pdf`.
    func page(_ number: Int, of pdf: String) -> CGPDFPage? {
        voicings[pdf]?.page(at: number)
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

    /// Draws each part of another voicing's PDF on clean paper over the same part of page `number`. The PDFs are
    /// laid out alike, so only the notes there change.
    func draw(_ overlays: [LessonOverlay], onPage number: Int, in context: CGContext, size: CGSize) {
        for overlay in overlays {
            guard let page = page(number, of: overlay.pdf) else { continue }
            let box = overlay.rect.cgRect(in: size)
            context.saveGState()
            context.clip(to: box)
            UIColor.white.setFill()
            context.fill(box)
            Self.draw(page, in: context, size: size)
            context.restoreGState()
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
