import Combine
import WebKit

final class CardsWebPage: ObservableObject {
    let webView = WKWebView.cards(scripts: [.chrome])
    @Published private(set) var isLoading = true
    @Published private(set) var canGoBack = false

    init(url: URL) {
        webView.publisher(for: \.isLoading).assign(to: &$isLoading)
        webView.publisher(for: \.canGoBack).assign(to: &$canGoBack)
        webView.load(URLRequest(url: url))
    }

    func goBack() {
        webView.goBack()
    }
}
