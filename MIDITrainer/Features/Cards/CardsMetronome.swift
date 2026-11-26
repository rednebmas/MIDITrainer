import Foundation

struct CardsMetronome: Equatable {
    let isOn: Bool
    let bpm: Int?

    init?(_ state: Any) {
        guard let state = state as? [String: Any], let isOn = state["on"] as? Bool else { return nil }
        self.isOn = isOn
        bpm = state["bpm"] as? Int
    }
}
