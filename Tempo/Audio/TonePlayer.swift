import AVFoundation
import Observation

/// Player ownership, file decoding and audio-session calls stay on this actor.
private actor ToneEngine {
    private var players: [String: AVAudioPlayer] = [:]

    func prepare() -> Bool {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            for name in ["countdown", "transition", "complete"] where players[name] == nil {
                guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else { return false }
                let player = try AVAudioPlayer(contentsOf: url)
                guard player.prepareToPlay() else { return false }
                players[name] = player
            }
            return true
        } catch { return false }
    }

    func play(_ name: String) -> Bool {
        stop()
        players[name]?.currentTime = 0
        return players[name]?.play() == true
    }

    func stop() { players.values.forEach { $0.stop() } }

    func releaseSession() {
        stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

@MainActor @Observable
final class TonePlayer {
    private let engine = ToneEngine()
    // AVAudioSession is process-wide: finishing an old workout must release it
    // before a new player's preparation activates it again.
    private static let commands = PersistenceQueue()
    private(set) var unavailable = false

    @discardableResult
    func prepare() -> Task<Void, Never> {
        Self.commands.enqueue { [self] in unavailable = !(await engine.prepare()) }
    }

    func play(_ event: WorkoutTimeline.Event) {
        let name: String
        switch event {
        case .countdown: name = "countdown"
        case .stepStarted: name = "transition"
        case .completed: name = "complete"
        }
        Self.commands.enqueue { [self] in
            if !(await engine.play(name)) { unavailable = true }
        }
    }

    func stop() { Self.commands.enqueue { [self] in await engine.stop() } }
    func releaseSession() { Self.commands.enqueue { [self] in await engine.releaseSession() } }
    func flush() async { await Self.commands.flush() }
}
