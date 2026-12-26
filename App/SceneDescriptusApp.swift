import SwiftUI
import AVFoundation
import Vision
import Speech
import UniformTypeIdentifiers

@main struct SceneDescriptusApp: App { var body: some Scene { WindowGroup { ContentView() } } }

@MainActor final class Model: ObservableObject {
    @Published var cues: [Cue] = []
    @Published var status = "Scene Descriptus iOS 1.2.0 build 4. Import a video to describe it. On-device only, nothing uploaded."
    @Published var busy = false
    @Published var interval: Double = 5
    @Published var speakResults = true
    @Published var useOCR = true
    @Published var useClassify = true
    @Published var useSpeech = true
    @Published var fileName = "No video imported"
    private let synth = AVSpeechSynthesizer()
    func announce(_ s: String) { status = s; UIAccessibility.post(notification: .announcement, argument: s) }
    func speak(_ s: String) { if speakResults { synth.stopSpeaking(at: .immediate); synth.speak(AVSpeechUtterance(string: s)) } }
    func describe(url: URL) async {
        busy = true; cues = []; fileName = url.lastPathComponent
        let access = url.startAccessingSecurityScopedResource(); defer { if access { url.stopAccessingSecurityScopedResource() } }
        announce("Describing \(fileName). Extracting frames every \(Int(interval)) seconds.")
        let asset = AVURLAsset(url: url)
        do {
            let dur = try await asset.load(.duration).seconds
            guard dur.isFinite, dur > 0 else { announce("Error: could not read video duration."); busy=false; return }
            let gen = AVAssetImageGenerator(asset: asset); gen.appliesPreferredTrackTransform = true
            gen.maximumSize = CGSize(width: 640, height: 640)
            var t = 0.0; var lastText = ""
            while t < dur {
                let time = CMTime(seconds: t, preferredTimescale: 600)
                if let cg = try? await gen.image(at: time).image {
                    var parts: [String] = []
                    if useClassify {
                        let req = VNClassifyImageRequest(); let h = VNImageRequestHandler(cgImage: cg)
                        try? h.perform([req])
                        let labels = (req.results ?? []).filter { $0.confidence > 0.25 }.prefix(3).map { $0.identifier.replacingOccurrences(of: "_", with: " ") }
                        if !labels.isEmpty { parts.append("Scene may show: " + labels.joined(separator: ", ")) }
                    }
                    if useOCR {
                        let req = VNRecognizeTextRequest(); req.recognitionLevel = .accurate
                        let h = VNImageRequestHandler(cgImage: cg); try? h.perform([req])
                        let texts = (req.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                        if !texts.isEmpty { parts.append("Text on screen: " + texts.joined(separator: " | ")) }
                    }
                    if parts.isEmpty { parts.append("No clear scene label or text recognised.") }
                    let text = parts.joined(separator: ". ")
                    if text != lastText { cues.append(Cue(start: t, end: min(t+interval, dur), text: text, kind: "scene")); lastText = text }
                }
                t += interval
                if Int(t) % 30 == 0 { announce("Describing, \(fmtTime(t)) of \(fmtTime(dur)), \(cues.count) descriptions so far.") }
            }
            if useSpeech { await transcribe(url: url, dur: dur) }
            cues.sort { $0.start < $1.start }
            announce("Done. \(cues.count) timeline entries for \(fileName), duration \(fmtTime(dur)).")
            speak("Done. \(cues.count) descriptions. First: \(cues.first?.text ?? "none")")
        } catch { announce("Error describing video: \(error.localizedDescription)") }
        busy = false
    }

    func describeYouTube(_ raw: String) async {
        guard let id = parseYouTubeId(raw) else {
            announce("Error. That is not a recognisable YouTube link. Paste a watch, shorts, live or youtu.be link."); return
        }
        busy = true; cues = []
        announce("Describing YouTube video from captions, in 5 minute chunks, any length. The video itself is not downloaded.")
        do {
            var title = "YouTube video"
            let watch = "https://www.youtube.com/watch?v=" + id
            if let enc = watch.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
               let u = URL(string: "https://www.youtube.com/oembed?url=" + enc + "&format=json"),
               let (d, _) = try? await URLSession.shared.data(from: u),
               let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                title = (obj["title"] as? String) ?? title
                if let a = obj["author_name"] as? String { announce("Video: " + title + ", by " + a + ".") }
            }
            fileName = title
            guard let listURL = URL(string: "https://www.youtube.com/api/timedtext?v=" + id + "&type=list") else { throw URLError(.badURL) }
            let (ld, _) = try await URLSession.shared.data(from: listURL)
            let list = String(data: ld, encoding: .utf8) ?? ""
            guard let track = pickCaptionTrack(list) else {
                announce("Error. No public captions are offered for this video. Download your own copy lawfully and import it for frame description.")
                busy = false; return
            }
            announce("Using " + track.lang + " captions. Downloading caption text only.")
            var q = "https://www.youtube.com/api/timedtext?v=" + id + "&lang=" + track.lang
            if let n = track.name, let enc = n.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) { q += "&name=" + enc }
            guard let capURL = URL(string: q) else { throw URLError(.badURL) }
            let (cd, _) = try await URLSession.shared.data(from: capURL)
            let cuesIn = parseTimedText(String(data: cd, encoding: .utf8) ?? "")
            if cuesIn.isEmpty {
                announce("Error. Caption track was empty. Import a lawfully downloaded copy for frame description.")
                busy = false; return
            }
            let chunks = chunkCaptions(cuesIn, chunk: 300)
            let total = cuesIn.map { $0.start + $0.dur }.max() ?? 0
            announce("Captions cover " + fmtTime(total) + ", " + String(chunks.count) + " chunks of 5 minutes.")
            for (i, ch) in chunks.enumerated() {
                cues.append(Cue(start: ch.start, end: ch.end, text: ch.text, kind: "youtube captions"))
                announce("Chunk " + String(i + 1) + " of " + String(chunks.count) + ", " + fmtTime(ch.start) + " to " + fmtTime(ch.end) + ".")
            }
            announce("YouTube description done. " + String(chunks.count) + " chunks for " + title + ". Timeline and export are ready.")
            speak("Done. " + String(chunks.count) + " chunks. First: " + (cues.first?.text ?? "none"))
        } catch {
            announce("YouTube description error. " + error.localizedDescription)
        }
        busy = false
    }
    func transcribe(url: URL, dur: Double) async {
        announce("Transcribing speech on device if available.")
        let auth = await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) } }
        guard auth == .authorized, let rec = SFSpeechRecognizer(locale: Locale(identifier: "en-NZ")), rec.isAvailable, rec.supportsOnDeviceRecognition else {
            announce("Speech transcription unavailable or not authorised. Scene descriptions still done."); return
        }
        let req = SFSpeechURLRecognitionRequest(url: url); req.requiresOnDeviceRecognition = true; req.shouldReportPartialResults = false
        let text: String = await withCheckedContinuation { c in
            var done = false
            rec.recognitionTask(with: req) { result, error in
                if done { return }
                if let r = result, r.isFinal { done=true; c.resume(returning: r.bestTranscription.formattedString) }
                else if error != nil { done=true; c.resume(returning: "") }
            }
        }
        if !text.isEmpty { cues.append(Cue(start: 0, end: dur, text: "Speech transcript: " + text, kind: "speech")) }
    }
}

struct ContentView: View {
    @StateObject var m = Model()
    @StateObject var dl = ModelDownloader()
    @StateObject var rt = RuntimeDownloader()
    @State var importing = false
    @State var youtubeLink = ""
    @State var exportText = ""
    @State var exporting = false
    var body: some View {
        NavigationStack {
            List {
                Section("Status") { Text(m.status).accessibilityLabel(m.status) }
                Section("YouTube video, any length") {
                    Text("Paste a link to a video you may access. Public captions are described in 5 minute chunks, however long it is. The video itself is not downloaded. For pictures, import a lawfully downloaded copy below.")
                    TextField("YouTube link", text: $youtubeLink)
                        .accessibilityLabel("YouTube link")
                    Button("Describe YouTube video from captions") { Task { await m.describeYouTube(youtubeLink) } }
                }
                Section("Video") {
                    Text(m.fileName)
                    Button("Import video from Files") { importing = true }
                    if m.busy { ProgressView("Describing") }
                }
                Section("Settings") {
                    Stepper("Frame every \(Int(m.interval)) seconds", value: $m.interval, in: 2...30, step: 1)
                    Toggle("Speak results", isOn: $m.speakResults)
                    Toggle("Read text on screen, OCR", isOn: $m.useOCR)
                    Toggle("Classify scene", isOn: $m.useClassify)
                    Toggle("Transcribe speech on device", isOn: $m.useSpeech)
                }
                Section("Timeline, \(m.cues.count) entries") {
                    ForEach(m.cues) { c in
                        Button("\(fmtTime(c.start)), \(c.kind): \(c.text)") { m.speak(c.text) }
                            .accessibilityHint("Double tap to hear this description spoken")
                    }
                }
                Section("Export") {
                    Button("Export SRT") { exportText = makeSRT(m.cues); exporting = true }
                    Button("Export WebVTT") { exportText = makeVTT(m.cues); exporting = true }
                    Button("Export plain text") { exportText = makeTXT(m.cues); exporting = true }
                }
                Section("Runtime and dependencies") {
                    Text(rt.bundledRuntimeReport())
                    Text(rt.message)
                    ForEach(runtimeCatalog) { e in
                        VStack(alignment:.leading) {
                            Text(e.name); Text(e.note)
                            HStack {
                                Button("Download and install \(e.name)") { rt.announce = m.announce; rt.download(e) }
                                Button("Pause") { rt.pause(e) }
                                Button("Delete") { rt.delete(e) }
                            }
                        }
                    }
                    Text("iOS limit, stated plainly: models, tokenizers and CoreML data can download and install in-app, but executable MLX/llama code cannot be downloaded and run unsigned. It must be bundled and signed into the next IPA; these buttons fetch the exact dependency archives and check what is bundled.")
                }
                Section("Download a model, optional") {
                    Text(DeviceCheck.current().summary)
                    Text(dl.message)
                    ForEach(modelCatalog) { e in
                        VStack(alignment:.leading) {
                            Text("\(e.name), about \(e.sizeMB) MB")
                            Text(modelVerdict(e, ramGB: DeviceCheck.current().ramGB, ios: DeviceCheck.current().ios, freeMB: DeviceCheck.current().freeMB))
                            Text(e.note + " Runtime: " + e.runtime)
                            HStack {
                                Button("Download \(e.name)") { dl.announce = m.announce; dl.download(e) }
                                Button("Pause") { dl.pause(e) }
                                Button("Resume") { dl.resume(e) }
                                Button("Delete") { dl.delete(e) }
                            }
                        }
                    }
                    Text("Honest limit: catalogue and downloader are ready, but MLX/llama inference runtime is not bundled yet, so a downloaded model cannot describe frames in this build. Apple Vision fallback stays active. Ship-empty, nothing bundled.")
                }
                Section("Diagnostics") {
                    Text("Version 1.2.0 build 4. On-device Vision OCR and classification, on-device speech if available. No cloud, no uploads, ship-empty. LiveContainer: normal app, import via Files.")
                    Text("Honest limit: Apple Vision labels are simpler than Ollama vision on laptop. Text reading is strong; scene meaning is basic.")
                }
            }.navigationTitle("Scene Descriptus")
            .fileImporter(isPresented: $importing, allowedContentTypes: [.movie, .video, .mpeg4Movie, .quickTimeMovie]) { r in
                if case .success(let url) = r { Task { await m.describe(url: url) } }
                else { m.announce("Import cancelled or failed.") }
            }
            .sheet(isPresented: $exporting) {
                NavigationStack { ScrollView { Text(exportText).textSelection(.enabled).padding() }
                    .navigationTitle("Export")
                    .toolbar { ShareLink(item: exportText) { Text("Share") } } }
            }
        }
    }
}
