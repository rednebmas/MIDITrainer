import SwiftUI
import WebKit

struct CardsWebView: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        webView.frame = container.bounds
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(webView)
        return container
    }

    func updateUIView(_ container: UIView, context: Context) {}
}

enum CardsScript: String {
    case chrome = "CardsChrome"
    case stage = "CardsStage"
    case webMIDI = "WebMIDIPolyfill"
}

extension WKWebView {
    static func cards(scripts: [CardsScript]) -> WKWebView {
        let webView = WKWebView(frame: .zero, configuration: .cards(scripts: scripts))
        webView.styleAsNative()
        return webView
    }

    private func styleAsNative() {
        isOpaque = false
        backgroundColor = .clear
        underPageBackgroundColor = .clear
        allowsLinkPreview = false
        allowsBackForwardNavigationGestures = false
        scrollView.backgroundColor = .clear
        scrollView.bounces = false
        scrollView.isScrollEnabled = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.pinchGestureRecognizer?.isEnabled = false
        #if DEBUG
        isInspectable = true
        #endif
    }
}

private extension WKWebViewConfiguration {
    static func cards(scripts: [CardsScript]) -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        for script in scripts {
            guard let url = Bundle.main.url(forResource: script.rawValue, withExtension: "js"),
                  let source = try? String(contentsOf: url, encoding: .utf8) else { continue }
            let userScript = WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true)
            configuration.userContentController.addUserScript(userScript)
        }
        return configuration
    }
}
