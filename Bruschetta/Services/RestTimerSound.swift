import AVFoundation
import SwiftUI

/// The sound played when a rest timer finishes. Stored in `@AppStorage(RestTimerSound.storageKey)`.
enum RestTimerSound: String, CaseIterable, Identifiable {
    case boxingBell
    case readySetGo
    case raceStart
    case steelA, steelB, steelC
    case pizzicatoA, pizzicatoB
    case saxA, saxB
    case hitA, hitB
    case chiptune
    case none

    static let storageKey = "restTimerSound"

    var id: Self { self }

    var label: String {
        switch self {
        case .boxingBell: return "Boxing Bell"
        case .readySetGo: return "Ready, Set, Go"
        case .raceStart: return "Race Start"
        case .steelA: return "Steel Drum 1"
        case .steelB: return "Steel Drum 2"
        case .steelC: return "Steel Drum 3"
        case .pizzicatoA: return "Pizzicato 1"
        case .pizzicatoB: return "Pizzicato 2"
        case .saxA: return "Sax 1"
        case .saxB: return "Sax 2"
        case .hitA: return "Stinger 1"
        case .hitB: return "Stinger 2"
        case .chiptune: return "Chiptune"
        case .none: return "None"
        }
    }

    /// Bundled audio file (in `Sounds/`, without extension) ; nil for `.none`.
    var fileName: String? {
        switch self {
        case .steelA: return "timer_steel_a"
        case .steelB: return "timer_steel_b"
        case .steelC: return "timer_steel_c"
        case .pizzicatoA: return "timer_pizzicato_a"
        case .pizzicatoB: return "timer_pizzicato_b"
        case .saxA: return "timer_sax_a"
        case .saxB: return "timer_sax_b"
        case .hitA: return "timer_hit_a"
        case .hitB: return "timer_hit_b"
        case .chiptune: return "timer_chiptune"
        case .boxingBell: return "timer_boxing_bell"
        case .readySetGo: return "timer_ready_set_go"
        case .raceStart: return "timer_race_start"
        case .none: return nil
        }
    }

    static var selected: RestTimerSound {
        RestTimerSound(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .boxingBell
    }
}

/// Plays rest timer sounds from bundled CC0 recordings (see SOUND_CREDITS.md).
@MainActor
final class RestTimerSoundPlayer {
    static let shared = RestTimerSoundPlayer()

    private var player: AVAudioPlayer?
    private var keepAlivePlayer: AVAudioPlayer?
    private static let sampleRate = 44100.0

    func playSelected() {
        play(RestTimerSound.selected)
    }

    /// Starts a silent audio loop for the length of a rest. With the `audio` background mode this keeps
    /// the app running while the phone is locked or the app is backgrounded, so the rest timer can
    /// still fire and play its sound.
    func beginKeepAlive() {
        guard keepAlivePlayer?.isPlaying != true else { return }
        activateSession()
        keepAlivePlayer = try? AVAudioPlayer(data: Self.wavData(from: [Float](repeating: 0, count: Int(Self.sampleRate))))
        keepAlivePlayer?.numberOfLoops = -1
        keepAlivePlayer?.prepareToPlay()
        keepAlivePlayer?.play()
    }

    /// Stops the silent loop and releases the audio session unless the end-of-rest sound is still playing.
    func endKeepAlive() {
        keepAlivePlayer?.stop()
        keepAlivePlayer = nil
        deactivateSessionWhenIdle()
    }

    private func activateSession() {
        // Playback is required to keep running in the background; mixing leaves the user's music playing.
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    private func deactivateSessionWhenIdle() {
        guard keepAlivePlayer == nil, player?.isPlaying != true else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func play(_ sound: RestTimerSound) {
        player?.stop()
        activateSession()

        // Release the session once the sound has finished, unless another rest has started.
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            self?.deactivateSessionWhenIdle()
        }

        guard let name = sound.fileName,
              let url = Bundle.main.url(forResource: name, withExtension: "m4a") else { return }
        player = try? AVAudioPlayer(contentsOf: url)
        player?.prepareToPlay()
        player?.play()
    }

    // MARK: - Silent keep-alive audio

    /// Wraps mono float samples as 16-bit PCM WAV data.
    private static func wavData(from samples: [Float]) -> Data {
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        let byteCount = samples.count * 2
        data.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36 + byteCount))
        data.append(contentsOf: Array("WAVEfmt ".utf8)); append(UInt32(16))
        append(UInt16(1)); append(UInt16(1))
        append(UInt32(sampleRate)); append(UInt32(sampleRate) * 2)
        append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); append(UInt32(byteCount))
        for sample in samples {
            append(Int16(max(-1, min(1, sample)) * Float(Int16.max)))
        }
        return data
    }
}
