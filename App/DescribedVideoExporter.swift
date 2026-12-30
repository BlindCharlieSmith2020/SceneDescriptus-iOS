import Foundation
import AVFoundation
import UIKit

/// Exports a professionally audio-described copy of the imported video:
/// each scene description is rendered with on-device text-to-speech,
/// placed at its cue time on its own audio track, and the original sound
/// is ducked underneath while the describer speaks. Burned-in captions
/// are optional. Output is an MP4 in Documents/DescribedVideos.
enum DescribedVideoExporter {
    struct Options {
        var spokenDescription = true
        var burnCaptions = false
        var voiceIdentifier: String? = nil
        /// AVSpeechUtterance rate; 0.5 is normal speed.
        var rate: Float = AVSpeechUtteranceDefaultSpeechRate
        /// Original-sound volume while the describer speaks (0...1).
        var duckVolume: Float = 0.2
    }

    struct ExportResult {
        var url: URL
        var spokenCount: Int
        var shiftedCount: Int
        var skippedCount: Int
    }

    enum ExportError: LocalizedError {
        case noVideoTrack
        case noDescriptions
        case speechRenderFailed(String)
        case exportFailed(String)
        var errorDescription: String? {
            switch self {
            case .noVideoTrack: return "the imported file has no video track iOS can read"
            case .noDescriptions: return "no scene descriptions to speak; describe the video first"
            case .speechRenderFailed(let m): return m
            case .exportFailed(let m): return m
            }
        }
    }

    /// English voices on this device, best first, for the voice picker.
    static func availableVoices() -> [AVSpeechSynthesisVoice] {
        let preferred = ["en-NZ", "en-AU", "en-GB", "en-US"]
        return AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") }
            .sorted {
                let a = preferred.firstIndex(of: $0.language) ?? 99
                let b = preferred.firstIndex(of: $1.language) ?? 99
                if a != b { return a < b }
                if $0.quality != $1.quality { return $0.quality.rawValue > $1.quality.rawValue }
                return $0.name < $1.name
            }
    }

    static func export(source: URL, cues: [Cue], options: Options = Options(),
                       stage: @escaping (String) -> Void,
                       progress: @escaping (Double) -> Void) async throws -> ExportResult {
        let asset = AVURLAsset(url: source)
        let duration = try await asset.load(.duration)
        let durationSeconds = duration.seconds
        guard durationSeconds.isFinite, durationSeconds > 0 else {
            throw ExportError.exportFailed("could not read the video duration")
        }
        guard let videoTrack = try await asset.loadTracks(withMediaType: .video).first else {
            throw ExportError.noVideoTrack
        }
        let audioTrack = try await asset.loadTracks(withMediaType: .audio).first
        let naturalSize = try await videoTrack.load(.naturalSize)
        let transform = try await videoTrack.load(.preferredTransform)
        let transformed = CGRect(origin: .zero, size: naturalSize).applying(transform).size
        let renderSize = CGSize(width: max(320, abs(transformed.width).rounded()),
                                height: max(240, abs(transformed.height).rounded()))

        // 1. Render the describer's voice, one file per cue.
        let adCues = options.spokenDescription ? audioDescriptionCues(cues) : []
        if options.spokenDescription && adCues.isEmpty { throw ExportError.noDescriptions }
        var rendered: [(cue: Cue, cueIndex: Int, file: URL, seconds: Double)] = []
        var renderSkipped = 0
        var tempDir: URL? = nil
        if !adCues.isEmpty {
            let dir = FileManager.default.temporaryDirectory
                .appendingPathComponent("SceneAD-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            tempDir = dir
            // Rendering to file can stall if the audio session is inactive
            // or the chosen voice is not downloaded. Activate a spoken-audio
            // session, preflight the voice with a short line, and fall back
            // to the system default voice instead of timing out.
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try? AVAudioSession.sharedInstance().setActive(true)
            var voice = options.voiceIdentifier.flatMap { AVSpeechSynthesisVoice(identifier: $0) }
                ?? availableVoices().first
            stage("Recording the description voice, \(adCues.count) descriptions"
                  + (voice.map { ", voice \($0.name)" } ?? "") + ". Checking the voice first.")
            let probe = dir.appendingPathComponent("probe.caf")
            do {
                _ = try await renderSpeech(text: "Scene description.", voice: voice,
                                           rate: options.rate, to: probe, stallSeconds: 12,
                                           heartbeat: {})
            } catch {
                stage("That description voice did not answer, so the system default voice will be used instead. Export continues.")
                voice = AVSpeechSynthesisVoice(language: "en-AU") ?? AVSpeechSynthesisVoice(language: "en-US")
                _ = try await renderSpeech(text: "Scene description.", voice: voice,
                                           rate: options.rate, to: probe, stallSeconds: 12,
                                           heartbeat: {})
            }
            for (i, cue) in adCues.enumerated() {
                // Short chunks render reliably; one stuck description is
                // retried once, then skipped loudly, never killing export.
                let chunks = speechChunks(cue.text)
                var cueRendered = false
                for (j, chunk) in chunks.enumerated() {
                    let file = dir.appendingPathComponent("ad-\(i)-\(j).caf")
                    var seconds: Double? = nil
                    for attempt in 0..<2 {
                        do {
                            seconds = try await renderSpeech(
                                text: chunk,
                                voice: attempt == 0 ? voice : AVSpeechSynthesisVoice(language: "en-AU"),
                                rate: options.rate, to: file, stallSeconds: 25,
                                heartbeat: {
                                    stage("Still recording description \(i + 1) of \(adCues.count). The voice is working, please wait.")
                                })
                            break
                        } catch {
                            if attempt == 0 {
                                stage("Description \(i + 1) stalled, retrying with the default voice.")
                            } else {
                                stage("Description \(i + 1) could not be recorded and will be skipped: \(error.localizedDescription)")
                            }
                        }
                    }
                    if let seconds {
                        rendered.append((cue, i, file, seconds))
                        cueRendered = true
                    }
                }
                if !cueRendered { renderSkipped += 1 }
                if (i + 1) % 5 == 0 || i + 1 == adCues.count {
                    stage("Recording description voice, \(i + 1) of \(adCues.count).")
                }
            }
            if rendered.isEmpty {
                throw ExportError.speechRenderFailed("the description voice could not record any description. Try a different Description voice, then export again, or use Play video with descriptions instead.")
            }
        }
        defer { if let tempDir { try? FileManager.default.removeItem(at: tempDir) } }

        // 2. Build the composition: picture, original sound, describer.
        let composition = AVMutableComposition()
        guard let compVideo = composition.addMutableTrack(withMediaType: .video,
                                                          preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw ExportError.exportFailed("could not create the described video track")
        }
        let fullRange = CMTimeRange(start: .zero, duration: duration)
        try compVideo.insertTimeRange(fullRange, of: videoTrack, at: .zero)

        var compAudio: AVMutableCompositionTrack? = nil
        if let audioTrack,
           let track = composition.addMutableTrack(withMediaType: .audio,
                                                   preferredTrackID: kCMPersistentTrackID_Invalid) {
            try? track.insertTimeRange(fullRange, of: audioTrack, at: .zero)
            compAudio = track
        }

        let starts = scheduledStarts(cueStarts: rendered.map { $0.cue.start },
                                     durations: rendered.map { $0.seconds },
                                     videoDuration: durationSeconds)
        var spokenIntervals: [(start: Double, end: Double)] = []
        var spokenCues = Set<Int>()
        var shifted = 0, skipped = renderSkipped
        if !rendered.isEmpty {
            guard let compAD = composition.addMutableTrack(withMediaType: .audio,
                                                           preferredTrackID: kCMPersistentTrackID_Invalid) else {
                throw ExportError.exportFailed("could not create the description audio track")
            }
            for (item, start) in zip(rendered, starts) {
                guard let start else { skipped += 1; continue }
                let adAsset = AVURLAsset(url: item.file)
                guard let adTrack = try await adAsset.loadTracks(withMediaType: .audio).first else {
                    skipped += 1; continue
                }
                let usable = min(item.seconds, durationSeconds - start)
                guard usable > 0.1 else { skipped += 1; continue }
                let range = CMTimeRange(start: .zero,
                                        duration: CMTime(seconds: usable, preferredTimescale: 600))
                do {
                    try compAD.insertTimeRange(range, of: adTrack,
                                               at: CMTime(seconds: start, preferredTimescale: 600))
                } catch { skipped += 1; continue }
                if !spokenCues.contains(item.cueIndex) {
                    spokenCues.insert(item.cueIndex)
                    if start > item.cue.start + 0.5 { shifted += 1 }
                }
                spokenIntervals.append((start, start + usable))
            }
            if spokenCues.isEmpty {
                throw ExportError.speechRenderFailed("the description voice could not be placed in the video")
            }
        }

        // 3. Duck the original sound under the describer.
        var audioMix: AVMutableAudioMix? = nil
        if let compAudio, !spokenIntervals.isEmpty {
            let params = AVMutableAudioMixInputParameters(track: compAudio)
            params.setVolume(1, at: .zero)
            for iv in mergedIntervals(spokenIntervals) {
                let fade = 0.25
                let downStart = max(0, iv.start - fade)
                params.setVolumeRamp(fromStartVolume: 1, toEndVolume: options.duckVolume,
                                     timeRange: CMTimeRange(start: CMTime(seconds: downStart, preferredTimescale: 600),
                                                            duration: CMTime(seconds: iv.start - downStart, preferredTimescale: 600)))
                params.setVolume(options.duckVolume, at: CMTime(seconds: iv.start, preferredTimescale: 600))
                let upEnd = min(durationSeconds, iv.end + fade)
                if upEnd > iv.end {
                    params.setVolumeRamp(fromStartVolume: options.duckVolume, toEndVolume: 1,
                                         timeRange: CMTimeRange(start: CMTime(seconds: iv.end, preferredTimescale: 600),
                                                                duration: CMTime(seconds: upEnd - iv.end, preferredTimescale: 600)))
                }
            }
            let mix = AVMutableAudioMix()
            mix.inputParameters = [params]
            audioMix = mix
        }

        // 4. Picture, with burned captions only if asked for.
        let videoComposition = AVMutableVideoComposition()
        videoComposition.renderSize = renderSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: 30)
        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = fullRange
        let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: compVideo)
        layerInstruction.setTransform(transform, at: .zero)
        instruction.layerInstructions = [layerInstruction]
        videoComposition.instructions = [instruction]
        if options.burnCaptions {
            let parentLayer = CALayer()
            parentLayer.frame = CGRect(origin: .zero, size: renderSize)
            let videoLayer = CALayer()
            videoLayer.frame = CGRect(origin: .zero, size: renderSize)
            parentLayer.addSublayer(videoLayer)
            let fontSize = max(20, min(54, renderSize.width / 26))
            for cue in cues where cue.end > cue.start {
                let text = CATextLayer()
                text.string = cue.text
                text.fontSize = fontSize
                text.font = UIFont.boldSystemFont(ofSize: fontSize)
                text.foregroundColor = UIColor.white.cgColor
                text.backgroundColor = UIColor.black.withAlphaComponent(0.65).cgColor
                text.alignmentMode = .center
                text.isWrapped = true
                text.contentsScale = 2
                text.frame = CGRect(x: renderSize.width * 0.04,
                                    y: renderSize.height * 0.03,
                                    width: renderSize.width * 0.92,
                                    height: renderSize.height * 0.24)
                text.opacity = 0
                let show = CABasicAnimation(keyPath: "opacity")
                show.fromValue = 1
                show.toValue = 1
                show.beginTime = AVCoreAnimationBeginTimeAtZero + cue.start
                show.duration = max(0.5, cue.end - cue.start)
                show.fillMode = .removed
                show.isRemovedOnCompletion = true
                text.add(show, forKey: "showCaption")
                text.displayIfNeeded()
                parentLayer.addSublayer(text)
            }
            videoComposition.animationTool = AVVideoCompositionCoreAnimationTool(
                postProcessingAsVideoLayer: videoLayer, in: parentLayer)
        }

        // 5. Export.
        let fm = FileManager.default
        let dir = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DescribedVideos")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let base = source.deletingPathExtension().lastPathComponent
        let suffix = options.spokenDescription ? "-audio-described" : "-described"
        let output = dir.appendingPathComponent(base + suffix + ".mp4")
        if fm.fileExists(atPath: output.path) { try? fm.removeItem(at: output) }

        guard let session = AVAssetExportSession(asset: composition,
                                                 presetName: AVAssetExportPresetHighestQuality) else {
            throw ExportError.exportFailed("iOS could not create an export session for this video")
        }
        session.outputURL = output
        session.outputFileType = .mp4
        session.shouldOptimizeForNetworkUse = true
        session.videoComposition = videoComposition
        session.audioMix = audioMix
        stage("Mixing the described video. Original sound ducks under the describer.")

        let progressTask = Task {
            var lastReported = -1
            while !Task.isCancelled {
                let pct = Int(session.progress * 100)
                if pct >= lastReported + 10 {
                    lastReported = pct
                    progress(Double(pct) / 100)
                }
                if session.status == .completed || session.status == .failed
                    || session.status == .cancelled { break }
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
        }
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            session.exportAsynchronously { done.resume() }
        }
        progressTask.cancel()
        guard session.status == .completed else {
            throw ExportError.exportFailed(session.error?.localizedDescription
                                           ?? "export ended with status \(session.status.rawValue)")
        }
        progress(1)
        return ExportResult(url: output, spokenCount: spokenCues.count,
                      shiftedCount: shifted, skippedCount: skipped)
    }

    /// Render one short chunk to a CAF file; returns its length in
    /// seconds. Stall detection: if no audio buffers arrive for
    /// `stallSeconds`, fail fast so the caller can retry/skip instead of
    /// waiting out a long blind timeout. A heartbeat keeps progress
    /// spoken while a slow voice works.
    private static func renderSpeech(text: String, voice: AVSpeechSynthesisVoice?,
                                     rate: Float, to file: URL, stallSeconds: Double,
                                     heartbeat: @escaping () -> Void) async throws -> Double {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = min(max(rate, AVSpeechUtteranceMinimumSpeechRate),
                             AVSpeechUtteranceMaximumSpeechRate)
        utterance.volume = 1
        let synth = AVSpeechSynthesizer()
        let ceiling = speechRenderTimeoutSeconds(chars: text.count)
        return try await withCheckedThrowingContinuation { (done: CheckedContinuation<Double, Error>) in
            let lock = NSLock()
            var audioFile: AVAudioFile? = nil
            var frames: AVAudioFramePosition = 0
            var sampleRate = 22050.0
            var finished = false
            var lastBuffer = Date()
            let started = Date()
            var lastHeartbeat = Date()
            func finish(_ result: Swift.Result<Double, Error>) {
                lock.lock()
                if finished { lock.unlock(); return }
                finished = true
                lock.unlock()
                if case .failure = result { synth.stopSpeaking(at: .immediate) }
                done.resume(with: result)
            }
            synth.write(utterance) { buffer in
                _ = synth // keep the synthesizer alive until rendering ends
                guard let pcm = buffer as? AVAudioPCMBuffer else { return }
                lock.lock(); lastBuffer = Date(); lock.unlock()
                if pcm.frameLength == 0 {
                    audioFile = nil // close the file before it is read back
                    if frames > 0 {
                        finish(.success(Double(frames) / sampleRate))
                    } else {
                        finish(.failure(ExportError.speechRenderFailed(
                            "the description voice produced no audio for: \(text)")))
                    }
                    return
                }
                do {
                    if audioFile == nil {
                        sampleRate = pcm.format.sampleRate
                        audioFile = try AVAudioFile(forWriting: file, settings: pcm.format.settings)
                    }
                    try audioFile?.write(from: pcm)
                    frames += AVAudioFramePosition(pcm.frameLength)
                } catch {
                    finish(.failure(ExportError.speechRenderFailed(
                        "could not save the description voice: \(error.localizedDescription)")))
                }
            }
            // Watchdog: stall or ceiling fails loudly, never hangs export.
            func watchdog() {
                DispatchQueue.global().asyncAfter(deadline: .now() + 5) {
                    lock.lock()
                    let isFinished = finished
                    let idle = Date().timeIntervalSince(lastBuffer)
                    lock.unlock()
                    if isFinished { return }
                    let elapsed = Date().timeIntervalSince(started)
                    if idle > stallSeconds {
                        finish(.failure(ExportError.speechRenderFailed(
                            "the description voice stopped responding while recording: \(text)")))
                        return
                    }
                    if elapsed > ceiling {
                        finish(.failure(ExportError.speechRenderFailed(
                            "the description voice timed out recording: \(text)")))
                        return
                    }
                    lock.lock()
                    let sinceHeartbeat = Date().timeIntervalSince(lastHeartbeat)
                    if sinceHeartbeat > 14 { lastHeartbeat = Date() }
                    lock.unlock()
                    if sinceHeartbeat > 14 { heartbeat() }
                    watchdog()
                }
            }
            watchdog()
        }
    }
}
