import Foundation

/// One way of voicing a section's music that he can pick in its tempo panel, such as the right hand's triads or
/// only their 3rd and 5th. The first a section lists is the page's own and carries only its name. Every other is
/// engraved in a PDF of its own, laid out exactly as the lesson's, and says which parts of it to draw over the page
/// and where its notes, marks and beats are there.
nonisolated struct LessonVoicing: Codable, Equatable, Sendable {
    struct Region: Codable, Equatable, Sendable {
        let page: Int
        let rect: LessonRect
    }

    let name: String
    let pdf: String?
    let regions: [Region]?
    let notes: [LessonNote]?
    let marks: [LessonMark]?
    let columns: [LessonColumn]?
}

/// A part of another voicing's PDF, drawn over the same part of the lesson's page.
nonisolated struct LessonOverlay: Equatable, Sendable {
    let pdf: String
    let rect: LessonRect
}

nonisolated extension LessonSection {
    /// The names he picks between, the page's own first; empty when the music has one voicing.
    var voicingNames: [String] {
        (voicings ?? []).map(\.name)
    }

    /// The name of the voicing this copy shows, or nil when the music has one voicing.
    var voicing: String? {
        shownVoicing?.name ?? voicings?.first?.name
    }
}

nonisolated extension LessonBundle {
    /// Every other voicing's PDF the lesson names.
    var voicingPDFs: [String] {
        Array(Set(sections.flatMap { ($0.voicings ?? []).compactMap(\.pdf) })).sorted()
    }

    /// What to draw over page `page` from other voicings' PDFs: the regions of each section shown in one.
    func overlays(onPage page: Int) -> [LessonOverlay] {
        sections.compactMap(\.shownVoicing).flatMap { voicing in
            guard let pdf = voicing.pdf else { return [LessonOverlay]() }
            return (voicing.regions ?? []).filter { $0.page == page }.map { LessonOverlay(pdf: pdf, rect: $0.rect) }
        }
    }
}
