import Foundation
import AVFoundation
import UIKit

/// Exports a copy of the imported video with the descriptions burned into
/// the picture as large captions at the bottom, timed to each cue.
/// Original audio is kept. Output is an MP4 in Documents/DescribedVideos.
enum DescribedVideoExporter {
    enum ExportError: LocalizedError {
        case noVideoTrack
        case exportFailed(String)
        var errorDescription: String? {
            switch self {
            case .noVideoTrack: return "the imported file has no video track iOS can read"
            case .exportFailed(let m): return m
            }
        }
    }

    static func export(source: URL, cues: [Cue],
                       progress: @escaping (Double) -> Void) async throws -> URL {
        let asset = AVURLAsset(url: source)
        let duration = try await asset.load(.duration)
        guard let videoTrack = try await asset.loadTracks(withMediaType: .video).first else {
            throw ExportError.noVideoTrack
        }
        let audioTrack = try await asset.loadTracks(withMediaType: .audio).first
        let naturalSize = try await videoTrack.load(.naturalSize)
        let transform = try await videoTrack.load(.preferredTransform)
        let transformed = CGRect(origin: .zero, size: naturalSize).applying(transform).size
        let renderSize = CGSize(width: max(320, abs(transformed.width).rounded()),
                                height: max(240, abs(transformed.height).rounded()))

        let composition = AVMutableComposition()
        guard let compVideo = composition.addMutableTrack(withMediaType: .video,
                                                          preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw ExportError.exportFailed("could not create the described video track")
        }
        let fullRange = CMTimeRange(start: .zero, duration: duration)
        try compVideo.insertTimeRange(fullRange, of: videoTrack, at: .zero)
        if let audioTrack,
           let compAudio = composition.addMutableTrack(withMediaType: .audio,
                                                       preferredTrackID: kCMPersistentTrackID_Invalid) {
            try? compAudio.insertTimeRange(fullRange, of: audioTrack, at: .zero)
        }

        // Caption layers, one per cue, visible only during that cue.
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

        let videoComposition = AVMutableVideoComposition()
        videoComposition.renderSize = renderSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: 30)
        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = fullRange
        let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: compVideo)
        layerInstruction.setTransform(transform, at: .zero)
        instruction.layerInstructions = [layerInstruction]
        videoComposition.instructions = [instruction]
        videoComposition.animationTool = AVVideoCompositionCoreAnimationTool(
            postProcessingAsVideoLayer: videoLayer, in: parentLayer)

        let fm = FileManager.default
        let dir = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DescribedVideos")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let base = source.deletingPathExtension().lastPathComponent
        let output = dir.appendingPathComponent(base + "-described.mp4")
        if fm.fileExists(atPath: output.path) { try? fm.removeItem(at: output) }

        guard let session = AVAssetExportSession(asset: composition,
                                                 presetName: AVAssetExportPresetHighestQuality) else {
            throw ExportError.exportFailed("iOS could not create an export session for this video")
        }
        session.outputURL = output
        session.outputFileType = .mp4
        session.shouldOptimizeForNetworkUse = true
        session.videoComposition = videoComposition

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
        return output
    }
}
