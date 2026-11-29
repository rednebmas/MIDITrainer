import Combine
import UIKit
import WebKit

final class CardsStage: NSObject, ObservableObject, WKNavigationDelegate, WKScriptMessageHandler {
    private static let messageName = "cardsStage"

    let webView = WKWebView.cards(scripts: [.chrome, .stage, .webMIDI])
    var onSessionLost: () -> Void = {}
    @Published private(set) var played = 0
    @Published private(set) var metronome: CardsMetronome?
    @Published var sheet: CardsDeckPage?
    @Published var isComposing = false

    private var targetPath: String?
    private var isBooted = false
    private var hasRecovered = false
    private var subscriptions: Set<AnyCancellable> = []

    init(midiService: MIDIService) {
        super.init()
        webView.configuration.userContentController.add(WeakScriptHandler(self), name: Self.messageName)
        webView.navigationDelegate = self
        webView.alpha = 0
        forwardMIDI(from: midiService)
    }

    func warmUp() {
        guard !isBooted, !webView.isLoading else { return }
        webView.load(URLRequest(url: CardsServer.web))
    }

    func show(path: String) {
        targetPath = path
        played = 0
        hasRecovered = false
        if isBooted {
            go(to: path)
        } else {
            webView.load(URLRequest(url: CardsServer.web.appending(path: path)))
        }
    }

    func park() {
        targetPath = nil
        webView.alpha = 0
        if isBooted { go(to: "/") }
    }

    func reset() {
        park()
        isBooted = false
        webView.loadHTMLString("", baseURL: nil)
    }

    func recover() -> Bool {
        guard !hasRecovered else { return false }
        reload()
        hasRecovered = true
        return true
    }

    func toggleMetronome() {
        call("toggleMetronome")
    }

    func openDeckSettings() {
        call("openSettings")
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard webView.url?.host == CardsServer.web.host else { return }
        isBooted = true
        go(to: targetPath ?? "/")
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        reload()
    }

    func reload() {
        isBooted = false
        if let targetPath { show(path: targetPath) } else { warmUp() }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any] else { return }
        if body["lost"] as? Bool == true { onSessionLost() }
        if body["played"] != nil { played += 1 }
        if let state = body["metronome"] { metronome = CardsMetronome(state) }
        if let path = body["path"] as? String, path == targetPath {
            UIView.animate(withDuration: 0.15) { self.webView.alpha = 1 }
        }
    }

    private func go(to path: String) {
        guard let argument = try? JSONEncoder().encode(path) else { return }
        call("go", String(decoding: argument, as: UTF8.self))
    }

    private func call(_ function: String, _ argument: String = "") {
        webView.evaluateJavaScript("window.__cardsStage.\(function)(\(argument))")
    }

    private func forwardMIDI(from midiService: MIDIService) {
        midiService.noteEvents
            .map { event -> [UInt8] in
                switch event {
                case .noteOn(let note, let velocity): [0x90, note, velocity]
                case .noteOff(let note): [0x80, note, 0]
                }
            }
            .merge(with: midiService.sustainEvents.map { [0xB0, 64, $0 ? 127 : 0] })
            .receive(on: DispatchQueue.main)
            .sink { [weak self] bytes in self?.sendMIDI(bytes) }
            .store(in: &subscriptions)
    }

    private func sendMIDI(_ bytes: [UInt8]) {
        guard isBooted, targetPath != nil, !isCovered || Self.isRelease(bytes) else { return }
        let list = bytes.map(String.init).joined(separator: ",")
        webView.evaluateJavaScript("window._receiveMIDIMessage && window._receiveMIDIMessage([\(list)])")
    }

    private var isCovered: Bool { sheet != nil || isComposing }

    private static func isRelease(_ bytes: [UInt8]) -> Bool {
        bytes.last == 0
    }
}

private final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
    private weak var target: WKScriptMessageHandler?

    init(_ target: WKScriptMessageHandler) {
        self.target = target
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}
