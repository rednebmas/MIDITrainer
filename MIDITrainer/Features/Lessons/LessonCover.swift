import UIKit

/// The cards laid over the beats he has to have read already: one for each run of covered beats along a line.
enum LessonCover {
    /// A card's corner, on a page 1024 points wide.
    private static let corner = 7.0

    static func path(over rects: [LessonRect], in size: CGSize) -> CGPath {
        let path = CGMutablePath()
        let corner = Self.corner * size.width / LessonPageLayout.designWidth
        for rect in rects {
            let card = rect.cgRect(in: size)
            let radius = min(corner, card.width / 2, card.height / 2)
            path.addRoundedRect(in: card, cornerWidth: radius, cornerHeight: radius)
        }
        return path
    }
}

extension CAShapeLayer {
    /// Takes a new shape at once, with no fade from the old one.
    func show(_ path: CGPath) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        self.path = path
        CATransaction.commit()
    }
}
