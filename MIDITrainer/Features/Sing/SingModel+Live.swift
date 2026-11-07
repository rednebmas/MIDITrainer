import Foundation

extension SingModel {
    static func live(settingsStore: SettingsStore) -> SingModel {
        let database: Database
        do {
            database = try Database()
        } catch {
            fatalError("Failed to open database: \(error)")
        }
        return SingModel(settingsStore: settingsStore, audio: makeAudio(), repository: SingResultRepository(db: database))
    }

    private static func makeAudio() -> SingAudio {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-simulatedSinging") { return SimulatedSingAudio() }
        #endif
        return LiveSingAudio()
    }
}
