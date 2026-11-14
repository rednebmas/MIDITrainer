import UIKit

enum ScreenCapture {
    static func image(of scene: UIWindowScene) -> UIImage? {
        let windows = scene.windows
            .filter { !$0.isHidden && $0.alpha > 0 }
            .sorted { $0.windowLevel.rawValue < $1.windowLevel.rawValue }
        guard let first = windows.first else { return nil }
        return UIGraphicsImageRenderer(bounds: first.bounds).image { _ in
            for window in windows {
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
            }
        }
    }
}
