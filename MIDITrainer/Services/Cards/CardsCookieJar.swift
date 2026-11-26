import Foundation
import WebKit

struct CardsCookieJar {
    private var store: WKHTTPCookieStore { WKWebsiteDataStore.default().httpCookieStore }

    func header(for url: URL) async -> [String: String] {
        let cookies = await store.allCookies().filter { matches($0, url: url) }
        return HTTPCookie.requestHeaderFields(with: cookies)
    }

    func store(from response: HTTPURLResponse, for url: URL) async {
        let headers = response.allHeaderFields.reduce(into: [String: String]()) { result, field in
            if let name = field.key as? String, let value = field.value as? String { result[name] = value }
        }
        for cookie in HTTPCookie.cookies(withResponseHeaderFields: headers, for: url) {
            await store.setCookie(cookie)
        }
    }

    func clear() async {
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        await WKWebsiteDataStore.default().removeData(ofTypes: types, modifiedSince: .distantPast)
    }

    private func matches(_ cookie: HTTPCookie, url: URL) -> Bool {
        guard let host = url.host else { return false }
        let domain = cookie.domain.hasPrefix(".") ? String(cookie.domain.dropFirst()) : cookie.domain
        return host == domain || host.hasSuffix("." + domain)
    }
}
