import Foundation
import Security

protocol SpotifyTokenKeeping: AnyObject {
    func load() -> SpotifyTokens?
    func save(_ tokens: SpotifyTokens)
    func clear()
}

/// A login kept only while the app runs, for the tests and the Simulator demo.
final class SpotifyTokensInMemory: SpotifyTokenKeeping {
    private(set) var tokens: SpotifyTokens?

    init(_ tokens: SpotifyTokens? = nil) {
        self.tokens = tokens
    }

    func load() -> SpotifyTokens? { tokens }
    func save(_ tokens: SpotifyTokens) { self.tokens = tokens }
    func clear() { tokens = nil }
}

/// His Spotify login in the keychain, on this device only. It can be read while the device is locked, once it
/// has been unlocked since it started, because the keys work with the screen off.
final class KeychainSpotifyTokens: SpotifyTokenKeeping {
    private let item: [CFString: Any]

    init(service: String = "com.sambender.miditrainer.spotify") {
        item = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: "login"]
    }

    func load() -> SpotifyTokens? {
        var found: CFTypeRef?
        let query = item.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        return try? JSONDecoder().decode(SpotifyTokens.self, from: data)
    }

    func save(_ tokens: SpotifyTokens) {
        guard let data = try? JSONEncoder().encode(tokens) else { return }
        clear()
        let kept = item.merging([kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { $1 }
        SecItemAdd(kept as CFDictionary, nil)
    }

    func clear() {
        SecItemDelete(item as CFDictionary)
    }
}
