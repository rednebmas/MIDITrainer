import Combine
import Foundation

extension TunervalModel {
    static func live(settingsStore: SettingsStore, midiService: MIDIService) -> TunervalModel {
        let database: Database
        do {
            database = try Database()
        } catch {
            fatalError("Failed to open database: \(error)")
        }
        return TunervalModel(
            settingsStore: settingsStore,
            sine: SineTonePlayer(),
            midi: MIDIBendTonePlayer(midiService: midiService, settingsStore: settingsStore),
            speaker: TunervalVoicePlayer(),
            repository: TunervalAnswerRepository(db: database),
            outputName: midiService.selectedOutputPublisher.map { $0?.name }.receive(on: DispatchQueue.main).eraseToAnyPublisher()
        )
    }
}
