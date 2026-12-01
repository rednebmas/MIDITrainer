import Foundation

/// Sounds the chime that marks a streak of clean passes, on this device's speaker.
final class LessonChimePlayer {
    static let shared = LessonChimePlayer()

    private let clips = ClipPlayer()

    func play(_ chime: LessonChime) {
        #if DEBUG
        if LessonDemo.mutesClick { return }
        #endif
        clips.play(chime.resourceName)
    }
}
