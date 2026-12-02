import Foundation

extension SectionPlayer.Finished {
    /// The time through as it is kept, played to `click`. One he left is never clean, and its missed bars are
    /// only those the music had passed.
    func kept(click: LessonPass.Click?) -> LessonPass {
        let (verdict, left) = (pass.verdict, pass.leftAtBar)
        let distance = ClickDistance(take: pass.take, green: verdict.green)
        return LessonPass(
            tempo: run.tempo, clickOn: run.clickOn, share: verdict.share,
            clean: left == nil && verdict.share >= run.section.requirement.share,
            offMs: distance?.typicalMs, leadMs: distance?.leadMs,
            missedBars: verdict.missedBars.filter { $0 < left ?? .max },
            metronome: click, covered: run.beatsCovered, voicing: run.section.voicing
        )
    }
}
