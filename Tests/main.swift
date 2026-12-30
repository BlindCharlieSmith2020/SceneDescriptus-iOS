import Foundation
let cues=[Cue(start:0,end:5,text:"Hello",kind:"scene")]
assert(makeSRT(cues).contains("00:00:00,000 --> 00:00:05,000"))
assert(makeVTT(cues).hasPrefix("WEBVTT"))
assert(makeTXT(cues).contains("[0:00] Hello"))
assert(modelCatalog.count>=3)
assert(modelVerdict(modelCatalog[0],ramGB:8,ios:18,freeMB:10000).contains("Recommended"))
assert(modelVerdict(modelCatalog[0],ramGB:2,ios:18,freeMB:10000).contains("Not recommended"))
print("tests passed")
// 1.1.1: direct file URLs, exact sizes, iPhone 17 Pro verdicts
for e in modelCatalog {
    assert(!e.files.isEmpty)
    for f in e.files { assert(f.url.contains("/resolve/main/"), f.url); assert(f.bytes > 0) }
}
assert(modelCatalog[0].files.contains { $0.path.hasSuffix(".gguf") && $0.path.contains("mmproj") })
assert(modelCatalog[0].totalBytes == 235022191)
assert(modelCatalog[1].totalBytes == 1705126127)
assert(modelCatalog[2].totalBytes == 864304176)
assert(modelCatalog[3].totalBytes == 1019893748)
// iPhone 17 Pro: 12 GB RAM, iOS 27.4, 256 GB storage (assume 100 GB free)
for e in modelCatalog {
    let v = modelVerdict(e, ramGB: 12, ios: 27.4, freeMB: 100000)
    assert(!v.contains("Not"), "\(e.id): \(v)")
}
for e in modelCatalog { print("catalogue \(e.id): \(e.files.count) files, \(e.totalBytes) bytes, verdict: \(modelVerdict(e, ramGB: 12, ios: 27.4, freeMB: 100000))") }
print("catalogue tests passed")
// YouTube any length
assert(parseYouTubeId("https://www.youtube.com/watch?v=jNQXAC9IVRw&t=3") == "jNQXAC9IVRw")
assert(parseYouTubeId("https://youtu.be/jNQXAC9IVRw") == "jNQXAC9IVRw")
assert(parseYouTubeId("https://www.youtube.com/shorts/jNQXAC9IVRw") == "jNQXAC9IVRw")
assert(parseYouTubeId("nope") == nil)
assert(chunkRanges(duration: 36000, chunk: 300).count == 120)
assert(parseTimedText("<transcript><text start=\"0\" dur=\"2\">Hi &amp; bye</text></transcript>").first?.text == "Hi & bye")
print("youtube tests passed")

// Bundled llama.cpp runtime: only the GGUF entry has a runnable pair
assert(ggufPair(modelCatalog[0]) != nil)
assert(ggufPair(modelCatalog[0])!.model.path == "SmolVLM2-256M-Video-Instruct-Q4_K_M.gguf")
assert(ggufPair(modelCatalog[0])!.mmproj.path.contains("mmproj"))
assert(ggufPair(modelCatalog[1]) != nil)
assert(ggufPair(modelCatalog[1])!.model.path == "SmolVLM2-2.2B-Instruct-Q4_K_M.gguf")
assert(ggufPair(modelCatalog[2]) == nil)
assert(ggufPair(modelCatalog[3]) == nil)
assert(runnableModelCatalog.count == 2)
assert(downloadOnlyModelCatalog.count == 2)
assert(runnableModelCatalog[1].totalBytes > runnableModelCatalog[0].totalBytes)
assert(modelCatalog[0].runtime.contains("bundled"))
print("gguf runtime tests passed")

// Audio description planning
assert(spokenDescriptionText("Scene may show: dog, park") == "Dog, park.")
assert(spokenDescriptionText("Text on screen: EXIT") == "On screen text: EXIT.")
assert(spokenDescriptionText("No clear scene label or text recognised.") == "")
let adCues = audioDescriptionCues([
    Cue(start: 5, end: 10, text: "Scene may show: a dog", kind: "scene"),
    Cue(start: 0, end: 5, text: "Scene may show: a dog", kind: "scene"),
    Cue(start: 10, end: 15, text: "Speech transcript: hello", kind: "speech"),
    Cue(start: 15, end: 20, text: "captions", kind: "youtube captions"),
    Cue(start: 20, end: 25, text: "A cat sleeps", kind: "scene"),
])
assert(adCues.count == 2 && adCues[0].start == 0 && adCues[1].text == "A cat sleeps.")
assert(mergedIntervals([(0, 2), (2.2, 4), (10, 12)]).count == 2)
assert(mergedIntervals([(0, 2), (5, 6)]).count == 2)
let sched = scheduledStarts(cueStarts: [0, 5, 10], durations: [7, 2, 2], videoDuration: 30)
assert(sched[0] == 0 && abs(sched[1]! - 7.15) < 0.001 && sched[2] == 10)
assert(scheduledStarts(cueStarts: [29], durations: [2], videoDuration: 30)[0] == 29)
assert(scheduledStarts(cueStarts: [31], durations: [2], videoDuration: 30)[0] == nil)
print("audio description tests passed")

// Speech chunking / timeout (1.7.0 voice-timeout fix)
assert(speechChunks("A dog runs. It jumps! Then sleeps?").count == 1)
assert(speechChunks(String(repeating: "word ", count: 100)).allSatisfy { $0.count <= 160 })
assert(speechChunks(String(repeating: "word ", count: 100)).count > 1)
assert(speechChunks("").isEmpty)
assert(speechRenderTimeoutSeconds(chars: 10) == 45)
assert(speechRenderTimeoutSeconds(chars: 100) == 150)
assert(speechRenderTimeoutSeconds(chars: 10000) == 300)
print("speech chunk tests passed")
