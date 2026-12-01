import AVFoundation

/// The shared audio session's two configurations: this is the only place that sets them.
nonisolated enum AudioSessionMode {
    case playback
    case singing

    func activate() throws {
        let session = AVAudioSession.sharedInstance()
        switch self {
        case .playback:
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        case .singing:
            // A2DP only: hands-free Bluetooth would replace the mic with a narrowband headset one.
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetoothA2DP])
        }
        try session.setActive(true)
    }

    static func deactivate() throws {
        try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Where the sound is going and how loud, for the audio log.
    static var state: String {
        let session = AVAudioSession.sharedInstance()
        let route = session.currentRoute.outputs.map(\.portType.rawValue).joined(separator: "+")
        return "route=\(route.isEmpty ? "none" : route) volume=\(session.outputVolume) category=\(session.category.rawValue)"
            + " rate=\(Int(session.sampleRate)) otherAudio=\(session.isOtherAudioPlaying)"
    }

    /// Changes the engine does nothing about, written in the audio log as they happen.
    static let loggedChanges: [(Notification.Name, String)] = [
        (AVAudioSession.routeChangeNotification, "the route changed"),
        (AVAudioSession.mediaServicesWereLostNotification, "media services were lost"),
        (AVAudioSession.mediaServicesWereResetNotification, "media services were reset")
    ]

    static var outputIsHeadphones: Bool {
        let headphonePorts: Set<AVAudioSession.Port> = [.headphones, .bluetoothA2DP, .bluetoothLE, .bluetoothHFP]
        return AVAudioSession.sharedInstance().currentRoute.outputs.contains { headphonePorts.contains($0.portType) }
    }
}
