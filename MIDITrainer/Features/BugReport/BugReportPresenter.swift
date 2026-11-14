import Combine
import SwiftUI
import UIKit

final class BugReportPresenter: ObservableObject {
    private let client = BugReportClient()
    private lazy var shakes = ShakeDetector { [weak self] in self?.present() }
    private var window: UIWindow?

    var isAvailable: Bool { client != nil }

    func start() {
        guard isAvailable else { return }
        shakes.start()
    }

    func present() {
        guard window == nil, let client, let scene = activeScene else { return }
        let model = BugReportModel(screenshot: ScreenCapture.image(of: scene), client: client) { [weak self] in
            self?.dismiss()
        }
        let sheet = UIHostingController(rootView: BugReportView(model: model))
        sheet.isModalInPresentation = true
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
        window.rootViewController?.present(sheet, animated: true)
        self.window = window
    }

    private var activeScene: UIWindowScene? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
    }

    private func dismiss() {
        window?.rootViewController?.dismiss(animated: true) { [weak self] in
            self?.window?.isHidden = true
            self?.window = nil
        }
    }
}
