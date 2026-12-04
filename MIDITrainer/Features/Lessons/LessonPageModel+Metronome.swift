import SwiftUI

/// The metronome panel's side of the page: the click it shows belongs to the section in focus, or runs by
/// itself in a lesson with nothing to play.
extension LessonPageModel {
    var metronomeSettings: Binding<MetronomeSettings> {
        Binding { self.settingsStore.lessons.metronome } set: { self.settingsStore.lessons.metronome = $0 }
    }

    /// The bar the music in focus is written in. Each length of bar keeps its own beats that click.
    private var barBeats: Int {
        tuned.map { Int($0.beatsPerBar.rounded()) } ?? settingsStore.lessons.metronome.freeBeats
    }

    var clickPattern: [Bool] {
        settingsStore.lessons.metronome.pattern(forBeats: barBeats)
    }

    var isClickSounding: Bool {
        metronome.isFreeRunning || (player.run?.clickOn ?? false)
    }

    func toggleBeat(_ index: Int) {
        var pattern = clickPattern
        pattern[index].toggle()
        settingsStore.lessons.metronome.patterns[barBeats] = pattern
    }

    func clickTheOne() {
        var pattern = clickPattern
        pattern[0] = true
        settingsStore.lessons.metronome.patterns[barBeats] = pattern
    }

    func changeBeatCount(by amount: Int) {
        let count = min(max(clickPattern.count + amount, MetronomeSettings.beatCounts.lowerBound), MetronomeSettings.beatCounts.upperBound)
        guard tuned != nil else {
            settingsStore.lessons.metronome.freeBeats = count
            return metronome.retune()
        }
        settingsStore.lessons.metronome.patterns[barBeats] = (clickPattern + Array(repeating: true, count: count)).prefix(count).map { $0 }
    }

    /// The panel's own play button: stops whatever is clicking, or starts the click by itself.
    func toggleMetronomeAlone() {
        if runningSection != nil { return stop() }
        metronome.toggleFreeRunning { [weak self] in
            (self?.tempo ?? 80, self?.barBeats ?? 4)
        }
    }
}
