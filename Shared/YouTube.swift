import Foundation

// Lawful route only: user pastes a link they may access; official oEmbed
// metadata + public caption track, chunked. Never downloads the video,
// bypasses sign-in/age/paywall, or strips DRM. Frames run on an imported
// lawfully downloaded copy (existing describe(url:), any length).
struct CaptionCue { let start: Double; let dur: Double; let text: String }

func parseYouTubeId(_ raw: String) -> String? {
    let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    let pats = [
        "(?:youtube\\.com|youtube-nocookie\\.com)/(?:watch\\?[^#]*v=|shorts/|live/|embed/|v/)([A-Za-z0-9_-]{11})",
        "youtu\\.be/([A-Za-z0-9_-]{11})",
        "music\\.youtube\\.com/watch\\?[^#]*v=([A-Za-z0-9_-]{11})",
        "^([A-Za-z0-9_-]{11})$"
    ]
    for p in pats {
        if let re = try? NSRegularExpression(pattern: p),
           let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
           let r = Range(m.range(at: 1), in: s) { return String(s[r]) }
    }
    return nil
}

func chunkRanges(duration: Double, chunk: Double = 300) -> [(Double, Double)] {
    guard duration > 0, chunk > 0 else { return [] }
    var out: [(Double, Double)] = []; var t = 0.0
    while t < duration { out.append((t, min(t + chunk, duration))); t += chunk }
    return out
}

func decodeEntities(_ s: String) -> String {
    var r = s.replacingOccurrences(of: "&amp;", with: "&")
        .replacingOccurrences(of: "&lt;", with: "<")
        .replacingOccurrences(of: "&gt;", with: ">")
        .replacingOccurrences(of: "&quot;", with: "\"")
        .replacingOccurrences(of: "&#39;", with: "'")
    r = r.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
    return r.trimmingCharacters(in: .whitespaces)
}

func parseTimedText(_ xml: String) -> [CaptionCue] {
    guard let re = try? NSRegularExpression(
        pattern: "<text start=\"([0-9.]+)\"(?: dur=\"([0-9.]+)\")?[^>]*>(.*?)</text>",
        options: [.dotMatchesLineSeparators]) else { return [] }
    return re.matches(in: xml, range: NSRange(xml.startIndex..., in: xml)).compactMap { m in
        func g(_ i: Int) -> String {
            guard let r = Range(m.range(at: i), in: xml) else { return "" }
            return String(xml[r])
        }
        let text = decodeEntities(g(3).replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression))
        if text.isEmpty { return nil }
        return CaptionCue(start: Double(g(1)) ?? 0, dur: Double(g(2)) ?? 0, text: text)
    }
}

func pickCaptionTrack(_ listXml: String) -> (lang: String, name: String?)? {
    guard let re = try? NSRegularExpression(pattern: "<track[^>]*lang_code=\"([^\"]+)\"[^>]*/>") else { return nil }
    var best: (String, String?, Int)? = nil
    for m in re.matches(in: listXml, range: NSRange(listXml.startIndex..., in: listXml)) {
        guard let tr = Range(m.range, in: listXml), let lr = Range(m.range(at: 1), in: listXml) else { continue }
        let tag = String(listXml[tr]); let lang = String(listXml[lr])
        var score = 0
        if lang.hasPrefix("en") { score += 4 }
        if !tag.contains("kind=\"asr\"") { score += 2 }
        var name: String? = nil
        if let nr = try? NSRegularExpression(pattern: "name=\"([^\"]+)\""),
           let nm = nr.firstMatch(in: tag, range: NSRange(tag.startIndex..., in: tag)),
           let r = Range(nm.range(at: 1), in: tag) { name = String(tag[r]) }
        if best == nil || score > best!.2 { best = (lang, name, score) }
    }
    guard let b = best else { return nil }
    return (b.0, b.1)
}

func chunkCaptions(_ cues: [CaptionCue], chunk: Double = 300) -> [(start: Double, end: Double, text: String)] {
    guard let end = cues.map({ $0.start + $0.dur }).max() else { return [] }
    return chunkRanges(duration: end, chunk: chunk).compactMap { a, b in
        let text = cues.filter { $0.start >= a && $0.start < b }.map { $0.text }.joined(separator: " ")
        return text.isEmpty ? nil : (a, b, text)
    }
}
