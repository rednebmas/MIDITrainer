import Foundation

nonisolated enum CardsServer {
    static let web = url(overrideKey: "CardsWebURL", production: "https://mflash.riker.tech")
    static let api = url(overrideKey: "CardsAPIURL", production: "https://mflash-api.riker.tech")

    private static func url(overrideKey: String, production: String) -> URL {
        #if DEBUG
        if let override = UserDefaults.standard.string(forKey: overrideKey), let url = URL(string: override) {
            return url
        }
        #endif
        return URL(string: production)!
    }
}
