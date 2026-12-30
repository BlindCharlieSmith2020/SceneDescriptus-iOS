import Foundation
struct Cue: Codable, Identifiable { var id=UUID(); var start: Double; var end: Double; var text: String; var kind: String }
func fmtTime(_ s: Double) -> String { let h=Int(s)/3600,m=(Int(s)%3600)/60,sec=Int(s)%60; return h>0 ? String(format:"%d:%02d:%02d",h,m,sec) : String(format:"%d:%02d",m,sec) }
func srtTime(_ s: Double) -> String { let ms=Int((s.truncatingRemainder(dividingBy:1))*1000); return String(format:"%02d:%02d:%02d,%03d",Int(s)/3600,(Int(s)%3600)/60,Int(s)%60,ms) }
func makeSRT(_ cues:[Cue])->String{ cues.enumerated().map{"\($0.offset+1)\n\(srtTime($0.element.start)) --> \(srtTime($0.element.end))\n\($0.element.text)\n"}.joined(separator:"\n") }
func makeVTT(_ cues:[Cue])->String{ "WEBVTT\n\n"+cues.map{"\(srtTime($0.start).replacingOccurrences(of:",",with:".")) --> \(srtTime($0.end).replacingOccurrences(of:",",with:"."))\n\($0.text)\n"}.joined(separator:"\n") }
func makeTXT(_ cues:[Cue])->String{ cues.map{"[\(fmtTime($0.start))] \($0.text)"}.joined(separator:"\n") }

// MARK: - Audio description planning (pure, host-tested)

/// Text as a professional describer would speak it: no app labels.
func spokenDescriptionText(_ raw: String) -> String {
    var t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    for prefix in ["Scene may show: ", "Scene may show:", "No clear scene label or text recognised."] {
        if t.hasPrefix(prefix) { t = String(t.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces) }
    }
    t = t.replacingOccurrences(of: "Text on screen: ", with: "On screen text: ")
    if let first = t.first, first.isLowercase { t = first.uppercased() + String(t.dropFirst()) }
    if !t.isEmpty && !".!?".contains(t.last!) { t += "." }
    return t
}

/// Scene cues only, cleaned and de-duplicated, in time order. Speech
/// transcripts and YouTube captions are not description and are excluded.
func audioDescriptionCues(_ cues: [Cue]) -> [Cue] {
    var out: [Cue] = []
    for cue in cues.sorted(by: { $0.start < $1.start }) where cue.kind == "scene" {
        let text = spokenDescriptionText(cue.text)
        if text.isEmpty || text == out.last?.text { continue }
        out.append(Cue(start: cue.start, end: cue.end, text: text, kind: cue.kind))
    }
    return out
}

/// Merge overlapping/adjacent ducking intervals so volume ramps never fight.
func mergedIntervals(_ intervals: [(start: Double, end: Double)], gap: Double = 0.3) -> [(start: Double, end: Double)] {
    let sorted = intervals.filter { $0.end > $0.start }.sorted { $0.start < $1.start }
    var out: [(start: Double, end: Double)] = []
    for iv in sorted {
        if var last = out.last, iv.start <= last.end + gap {
            last.end = max(last.end, iv.end); out[out.count - 1] = last
        } else { out.append(iv) }
    }
    return out
}

/// Where each rendered description actually sits: at its cue time, pushed
/// later only so descriptions never talk over each other.
func scheduledStarts(cueStarts: [Double], durations: [Double], videoDuration: Double) -> [Double?] {
    var nextFree = 0.0
    return zip(cueStarts, durations).map { start, dur in
        let at = max(start, nextFree)
        guard at < videoDuration else { return nil }
        nextFree = at + dur + 0.15
        return at
    }
}

/// Split a description into short speakable chunks. AVSpeechSynthesizer
/// file rendering can stall on long utterances or an undownloaded voice;
/// short chunks render reliably and let progress be reported per chunk.
func speechChunks(_ text: String, maxChars: Int = 160) -> [String] {
    let limit = max(40, maxChars)
    var sentences: [String] = []
    var current = ""
    for ch in text {
        current.append(ch)
        if ".!?".contains(ch) {
            sentences.append(current.trimmingCharacters(in: .whitespaces))
            current = ""
        }
    }
    let tail = current.trimmingCharacters(in: .whitespaces)
    if !tail.isEmpty { sentences.append(tail) }
    var chunks: [String] = []
    for sentence in sentences where !sentence.isEmpty {
        if sentence.count <= limit {
            if let last = chunks.last, last.count + 1 + sentence.count <= limit {
                chunks[chunks.count - 1] = last + " " + sentence
            } else { chunks.append(sentence) }
        } else {
            var rest = sentence
            while rest.count > limit {
                let cut = rest.index(rest.startIndex, offsetBy: limit)
                let head = String(rest[..<cut])
                let split = head.lastIndex(of: " ") ?? cut
                chunks.append(String(rest[..<split]).trimmingCharacters(in: .whitespaces))
                rest = String(rest[split...]).trimmingCharacters(in: .whitespaces)
            }
            if !rest.isEmpty { chunks.append(rest) }
        }
    }
    return chunks.filter { !$0.isEmpty }
}

/// Generous, length-based ceiling for rendering one chunk. The real
/// guard is stall detection (no audio buffers); this only stops a
/// genuinely stuck render from hanging the export forever.
func speechRenderTimeoutSeconds(chars: Int) -> Double {
    min(300, max(45, Double(chars) * 1.5))
}
