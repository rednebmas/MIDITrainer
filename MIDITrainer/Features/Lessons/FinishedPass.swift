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
            metronome: click, covered: run.beatsCovered, voicing: run.section.voicing, playAlong: run.playAlong ? true : nil
        )
    }

    /// The time through as the easier-way offer weighs it: asked only for the hands he played. Nil when he
    /// struck nothing that can be placed.
    func tried(click: LessonPass.Click?) -> EasierOffer.Try? {
        guard let hands = HandsPlayed(pass.take) else { return nil }
        let his = JudgedPass(take: pass.take, verdict: hands.verdict(of: pass), leftAtBar: pass.leftAtBar)
        return EasierOffer.Try(hands: hands, pass: Self(run: run, pass: his).kept(click: click))
    }
}
