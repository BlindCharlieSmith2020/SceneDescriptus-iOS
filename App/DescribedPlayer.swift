import Foundation
import AVFoundation

/// Play the imported video in-app with descriptions spoken live at
/// their cues, original sound ducked underneath — no export needed,
/// so no voice-rendering timeout can block it.
@MainActor final class DescribedPlayer: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published var player: AVPlayer? = nil
    @Published var isPlaying = false
    @Published var status = "No video playing. Describe a video, then tap Play video with descriptions."
    @Published var currentDescription = ""

    private let synth = AVSpeechSynthesizer()
    private var cues: [Cue] = []
    private var nextIndex = 0
    private var pending: [Cue] = []
    private var speaking = false
    private var suppressCancel = false
    private var timeObserver: Any? = nil
    private var endObserver: NSObjectProtocol? = nil
    private var voice: AVSpeechSynthesisVoice? = nil
    private var rate: Float = AVSpeechUtteranceDefaultSpeechRate
    private var duckVolume: Float = 0.2
    private var announce: (String) -> Void = { _ in }

    override init() {
        super.init()
        synth.delegate = self
    }

    func start(url: URL, cues allCues: [Cue], voiceIdentifier: String?,
               rate: Float, duckVolume: Float, announce: @escaping (String) -> Void) {
        stop(announceIt: false)
        self.announce = announce
        cues = audioDescriptionCues(allCues)
        guard !cues.isEmpty else {
            status = "No scene descriptions yet. Describe the video first, then play it with descriptions."
            announce(status)
            return
        }
        self.voice = voiceIdentifier.flatMap { AVSpeechSynthesisVoice(identifier: $0) }
            ?? DescribedVideoExporter.availableVoices().first
        self.rate = rate
        self.duckVolume = duckVolume
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        let avPlayer = AVPlayer(url: url)
        avPlayer.volume = 1
        player = avPlayer
        nextIndex = 0
        pending = []
        speaking = false
        currentDescription = ""
        timeObserver = avPlayer.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600), queue: .main) { [weak self] time in
            Task { @MainActor in self?.tick(time.seconds) }
        }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: avPlayer.currentItem, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.finished() }
        }
        avPlayer.play()
        isPlaying = true
        status = "Playing with \(cues.count) spoken descriptions. Original sound ducks under the describer."
        announce(status)
        tick(0)
    }

    private func tick(_ seconds: Double) {
        guard isPlaying else { return }
        while nextIndex < cues.count && cues[nextIndex].start <= seconds {
            pending.append(cues[nextIndex])
            nextIndex += 1
        }
        if !speaking { speakNext() }
    }

    private func speakNext() {
        guard isPlaying else { return }
        // Never fall far behind the picture: keep the two newest waiting
        // descriptions and drop older ones rather than narrating the past.
        if pending.count > 2 { pending.removeFirst(pending.count - 2) }
        guard let cue = pending.first else {
            player?.volume = 1
            return
        }
        pending.removeFirst()
        speaking = true
        player?.volume = duckVolume
        currentDescription = cue.text
        status = "Describer at \(fmtTime(cue.start)): \(cue.text)"
        let utterance = AVSpeechUtterance(string: cue.text)
        utterance.voice = voice
        utterance.rate = min(max(rate, AVSpeechUtteranceMinimumSpeechRate),
                             AVSpeechUtteranceMaximumSpeechRate)
        utterance.volume = 1
        synth.speak(utterance)
    }

    func pause() {
        guard player != nil, isPlaying else { return }
        player?.pause()
        if speaking { synth.pauseSpeaking(at: .word) }
        isPlaying = false
        status = "Paused at \(fmtTime(player?.currentTime().seconds ?? 0))."
        announce(status)
    }

    func resume() {
        guard let player, !isPlaying else { return }
        player.play()
        if speaking { synth.continueSpeaking() }
        isPlaying = true
        status = "Playing with descriptions."
        announce(status)
        tick(player.currentTime().seconds)
    }

    func seek(by delta: Double) {
        guard let player else { return }
        let target = max(0, player.currentTime().seconds + delta)
        suppressCancel = true
        synth.stopSpeaking(at: .immediate)
        speaking = false
        pending = []
        nextIndex = cues.firstIndex { $0.start > target } ?? cues.count
        player.volume = 1
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600))
        status = "Moved to \(fmtTime(target))."
        announce(status)
    }

    func stop(announceIt: Bool = true) {
        if let timeObserver, let player { player.removeTimeObserver(timeObserver) }
        timeObserver = nil
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
        suppressCancel = true
        synth.stopSpeaking(at: .immediate)
        speaking = false
        pending = []
        player?.pause()
        player = nil
        isPlaying = false
        currentDescription = ""
        status = "Stopped."
        if announceIt { announce(status) }
    }

    private func finished() {
        isPlaying = false
        if !speaking { player?.volume = 1 }
        status = "Video finished. \(cues.count) descriptions were available."
        announce(status)
    }

    // AVSpeechSynthesizerDelegate (called off the main actor)
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                                       didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            speaking = false
            speakNext()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                                       didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            speaking = false
            if suppressCancel { suppressCancel = false; return }
            speakNext()
        }
    }
}
