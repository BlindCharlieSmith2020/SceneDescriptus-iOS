import SwiftUI
import AVKit
import AVFoundation
import Vision
import Speech
import UniformTypeIdentifiers
import PhotosUI

@main struct SceneDescriptusApp: App { var body: some Scene { WindowGroup { ContentView() } } }

@MainActor final class Model: ObservableObject {
    @Published var cues: [Cue] = []
    @Published var status = "Scene Descriptus iOS 1.7.0 build 13. Import a video to describe it. On-device only, nothing uploaded."
    @Published var busy = false
    @Published var interval: Double = 5
    @Published var speakResults = true
    @Published var useOCR = true
    @Published var useClassify = true
    @Published var useSpeech = true
    @Published var useDownloadedModel = true
    @Published var preferLargerModel = true
    @Published var describedVideoURL: URL? = nil
    @Published var adVoiceId: String = DescribedVideoExporter.availableVoices().first?.identifier ?? ""
    @Published var adSpeedPercent: Double = 100
    @Published var adDuckPercent: Double = 20
    @Published var adBurnCaptions = false
    private(set) var importedVideoURL: URL? = nil
    private let llama = LlamaDescriber()
    var modelsDir: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Models") }
    @Published var fileName = "No video imported"
    private let synth = AVSpeechSynthesizer()
    func announce(_ s: String) { status = s; UIAccessibility.post(notification: .announcement, argument: s) }
    func speak(_ s: String) { if speakResults { synth.stopSpeaking(at: .immediate); synth.speak(AVSpeechUtterance(string: s)) } }
    // LiveContainer: a security-scoped URL from Files often cannot be read
    // by AVFoundation inside the guest container. Always copy the picked
    // file into our own container first, then describe the copy.
    static func copyIntoContainer(_ picked: URL) throws -> URL {
        let access = picked.startAccessingSecurityScopedResource()
        defer { if access { picked.stopAccessingSecurityScopedResource() } }
        let fm = FileManager.default
        let dir = fm.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("ImportedVideos")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        var dest = dir.appendingPathComponent(picked.lastPathComponent.isEmpty ? "video.mp4" : picked.lastPathComponent)
        if fm.fileExists(atPath: dest.path) { try? fm.removeItem(at: dest) }
        do { try fm.copyItem(at: picked, to: dest) }
        catch {
            // Fallback: stream-copy via FileHandle (some providers refuse copyItem)
            guard let src = try? FileHandle(forReadingFrom: picked) else { throw error }
            fm.createFile(atPath: dest.path, contents: nil)
            let dst = try FileHandle(forWritingTo: dest)
            while true { let chunk = try src.read(upToCount: 1_048_576) ?? Data(); if chunk.isEmpty { break }; try dst.write(contentsOf: chunk) }
            try dst.close(); try src.close()
        }
        let size = (try? fm.attributesOfItem(atPath: dest.path)[.size] as? NSNumber)??.int64Value ?? 0
        guard size > 0 else { throw NSError(domain: "SceneDescriptus", code: 1, userInfo: [NSLocalizedDescriptionKey: "copied file is empty"]) }
        return dest
    }
    func describe(url picked: URL) async {
        busy = true; cues = []; fileName = picked.lastPathComponent
        announce("Importing \(fileName). Copying it into Scene Descriptus so LiveContainer can read it.")
        let url: URL
        do { url = try Self.copyIntoContainer(picked) }
        catch { announce("Import failed for \(fileName): \(error.localizedDescription) Try Import video from Photos, or copy the file into Files, On My iPhone, Scene Descriptus, then import again."); busy = false; return }
        importedVideoURL = url; describedVideoURL = nil
        let sizeMB = ((try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)??.doubleValue ?? 0) / 1_000_000
        announce("Imported \(fileName), \(String(format: "%.1f", sizeMB)) megabytes. Opening it now.")
        var modelEntry: ModelEntry? = nil
        if useDownloadedModel, let entry = LlamaDescriber.downloadedGGUFEntry(modelsDir: modelsDir, preferLarger: preferLargerModel) {
            announce("Loading downloaded vision model \(entry.name) with bundled llama.cpp runtime. This can take a while first time.")
            let dir = modelsDir
            let loaded = await Task.detached(priority: .userInitiated) { [llama] in
                llama.load(entry: entry, modelsDir: dir)
            }.value
            if loaded { modelEntry = entry }
            else { announce("Vision model load failed: \(llama.lastError ?? "unknown error") Apple Vision fallback will be used.") }
        }
        defer { llama.unload() }
        announce("Describing \(fileName). Extracting frames every \(Int(interval)) seconds." + (modelEntry != nil ? " Using downloaded model \(modelEntry!.name)." : " Using Apple Vision fallback."))
        let asset = AVURLAsset(url: url)
        do {
            let dur = try await asset.load(.duration).seconds
            guard dur.isFinite, dur > 0 else { announce("Error: imported \(fileName) but could not read its duration. It may use a codec iOS cannot decode; MP4 H.264 and MOV work best."); busy=false; return }
            let gen = AVAssetImageGenerator(asset: asset); gen.appliesPreferredTrackTransform = true
            gen.maximumSize = CGSize(width: 640, height: 640)
            var t = 0.0; var lastText = ""
            while t < dur {
                let time = CMTime(seconds: t, preferredTimescale: 600)
                if let cg = try? await gen.image(at: time).image {
                    var parts: [String] = []
                    if modelEntry != nil {
                        let prompt = "Describe this video frame in detail for a blind viewer: people, actions, setting, objects, colours and any visible text. Be concrete, two or three sentences."
                        let described = await Task.detached(priority: .userInitiated) { [llama] in
                            llama.describe(cgImage: cg, prompt: prompt)
                        }.value
                        if let described, !described.isEmpty { parts.append(described) }
                        else { announce("Vision model failed on frame at \(fmtTime(t)): \(llama.lastError ?? "unknown error") Using Apple Vision for this frame.") }
                    }
                    if useClassify && parts.isEmpty {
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

    func exportDescribedVideo(spoken: Bool = true) async {
        guard let source = importedVideoURL else {
            announce("No imported video yet. Import and describe a video first, then export the described copy."); return
        }
        guard !cues.isEmpty else {
            announce("No descriptions yet. Describe the video first, then export the described copy."); return
        }
        busy = true
        var options = DescribedVideoExporter.Options()
        options.spokenDescription = spoken
        options.burnCaptions = spoken ? adBurnCaptions : true
        options.voiceIdentifier = adVoiceId.isEmpty ? nil : adVoiceId
        options.rate = Float(0.5 * adSpeedPercent / 100)
        options.duckVolume = Float(adDuckPercent / 100)
        let count = spoken ? audioDescriptionCues(cues).count : cues.count
        announce(spoken
            ? "Exporting audio-described video with \(count) spoken descriptions mixed into the sound, like a professionally described video. Original sound ducks under the describer. This can take a while for a long video."
            : "Exporting described video with \(count) descriptions burned into the picture as large captions. Original sound is kept. This can take a while for a long video.")
        do {
            let result = try await DescribedVideoExporter.export(source: source, cues: cues, options: options,
                stage: { message in Task { @MainActor in self.announce(message) } },
                progress: { fraction in Task { @MainActor in self.announce("Exporting described video, \(Int(fraction * 100)) percent.") } })
            describedVideoURL = result.url
            let sizeMB = ((try? FileManager.default.attributesOfItem(atPath: result.url.path)[.size] as? NSNumber)??.doubleValue ?? 0) / 1_000_000
            var detail = ""
            if spoken {
                detail = " \(result.spokenCount) descriptions spoken."
                if result.shiftedCount > 0 { detail += " \(result.shiftedCount) started a little late so descriptions never talk over each other." }
                if result.skippedCount > 0 { detail += " \(result.skippedCount) did not fit before the video ended." }
            }
            announce("Described video exported: \(result.url.lastPathComponent), \(String(format: "%.1f", sizeMB)) megabytes, in Files, On My iPhone, Scene Descriptus, DescribedVideos.\(detail) Use Share described video to send it.")
            speak("Described video exported.")
        } catch {
            announce("Described video export failed: \(error.localizedDescription) Descriptions and SRT export still work.")
        }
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
    @StateObject var describedPlayer = DescribedPlayer()
    @State var importing = false
    @State var photoItem: PhotosPickerItem? = nil
    @State var pickingPhoto = false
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
                    Button("Import video from Photos") { pickingPhoto = true }
                    Text("MP4 and MOV work best. The file is copied into Scene Descriptus first, so it opens inside LiveContainer too.")
                    if m.busy { ProgressView("Describing") }
                }
                Section("Settings") {
                    Stepper("Frame every \(Int(m.interval)) seconds", value: $m.interval, in: 2...30, step: 1)
                    Toggle("Speak results", isOn: $m.speakResults)
                    Toggle("Read text on screen, OCR", isOn: $m.useOCR)
                    Toggle("Classify scene", isOn: $m.useClassify)
                    Toggle("Transcribe speech on device", isOn: $m.useSpeech)
                    Toggle("Use downloaded vision model when available", isOn: $m.useDownloadedModel)
                    Toggle("Prefer larger downloaded model", isOn: $m.preferLargerModel)
                }
                Section("Timeline, \(m.cues.count) entries") {
                    ForEach(m.cues) { c in
                        Button("\(fmtTime(c.start)), \(c.kind): \(c.text)") { m.speak(c.text) }
                            .accessibilityHint("Double tap to hear this description spoken")
                    }
                }
                Section("Play with descriptions") {
                    Button("Play video with descriptions") {
                        if let url = m.importedVideoURL {
                            describedPlayer.start(url: url, cues: m.cues,
                                voiceIdentifier: m.adVoiceId.isEmpty ? nil : m.adVoiceId,
                                rate: Float(0.5 * m.adSpeedPercent / 100),
                                duckVolume: Float(m.adDuckPercent / 100),
                                announce: { m.announce($0) })
                        } else {
                            m.announce("No imported video yet. Import and describe a video first, then play it with descriptions.")
                        }
                    }
                    Text("Plays the video here and speaks each scene description live at its moment, original sound ducked underneath. No export needed. Uses the Description voice, speed and ducking choices in Export below.")
                    if let avPlayer = describedPlayer.player {
                        VideoPlayer(player: avPlayer).frame(height: 220)
                    }
                    Text(describedPlayer.status).accessibilityLabel(describedPlayer.status)
                    if !describedPlayer.currentDescription.isEmpty {
                        Text("Describer: \(describedPlayer.currentDescription)")
                    }
                    if describedPlayer.isPlaying {
                        Button("Pause described playback") { describedPlayer.pause() }
                    } else if describedPlayer.player != nil {
                        Button("Resume described playback") { describedPlayer.resume() }
                    }
                    Button("Back 10 seconds") { describedPlayer.seek(by: -10) }
                    Button("Forward 10 seconds") { describedPlayer.seek(by: 10) }
                    Button("Stop described playback") { describedPlayer.stop() }
                }
                Section("Export") {
                    Button("Export audio-described video, spoken descriptions") { Task { await m.exportDescribedVideo(spoken: true) } }
                    Text("Makes an MP4 copy like a professionally described video: a describer voice speaks each scene description at its moment, and the original sound ducks underneath while they speak. Saved in Files, On My iPhone, Scene Descriptus, DescribedVideos.")
                    Picker("Description voice", selection: $m.adVoiceId) {
                        ForEach(DescribedVideoExporter.availableVoices(), id: \.identifier) { voice in
                            Text("\(voice.name), \(voice.language)").tag(voice.identifier)
                        }
                    }
                    Stepper("Description voice speed \(Int(m.adSpeedPercent)) percent", value: $m.adSpeedPercent, in: 70...130, step: 10)
                    Stepper("Original sound under describer \(Int(m.adDuckPercent)) percent", value: $m.adDuckPercent, in: 0...60, step: 10)
                    Toggle("Also burn captions into picture", isOn: $m.adBurnCaptions)
                    Button("Export described video, descriptions burned into picture only") { Task { await m.exportDescribedVideo(spoken: false) } }
                    if let described = m.describedVideoURL {
                        ShareLink(item: described) { Text("Share described video, \(described.lastPathComponent)") }
                    }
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
                    Text("llama.cpp with libmtmd vision is bundled and signed into this IPA, so the downloaded SmolVLM2 GGUF model can describe frames. MLX is not bundled: MLX models below are download-only for now. Source archive buttons are optional inspection only; nothing downloaded is executed.")
                }
                Section("Download a model that runs in this app, optional") {
                    Text(DeviceCheck.current().summary)
                    Text(dl.message)
                    ForEach(runnableModelCatalog) { e in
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
                    Text("Ship-empty: no model is bundled. SmolVLM2 256M GGUF (224 MB) is the quick one. SmolVLM2 2.2B GGUF (about 1.7 GB) is the larger model with better descriptions and slower frames; with Prefer larger downloaded model on, it is used automatically once downloaded. Apple Vision fallback stays active when no GGUF model is downloaded.")
                }
                Section("Download-only models, cannot run yet") {
                    Text("Apple FastVLM 0.5B MLX and SmolVLM 500M need the MLX runtime bundled and signed into the IPA at build time; iOS cannot install or run downloaded unsigned executable code, and that MLX build is not done yet. Downloading these (824 MB and 973 MB) will not describe frames. The larger model that does run is SmolVLM2 2.2B GGUF above.")
                    ForEach(downloadOnlyModelCatalog) { e in
                        VStack(alignment:.leading) {
                            Text("\(e.name), about \(e.sizeMB) MB, download only, cannot run yet")
                            Text(e.note + " Runtime: " + e.runtime)
                            HStack {
                                Button("Download anyway, cannot run yet, \(e.name)") { dl.announce = m.announce; dl.download(e) }
                                Button("Pause") { dl.pause(e) }
                                Button("Delete") { dl.delete(e) }
                            }
                        }
                    }
                }
                Section("Diagnostics") {
                    Text("Version 1.7.0 build 13. Bundled llama.cpp + libmtmd runtime; downloaded SmolVLM2 GGUF describes frames. On-device Vision OCR and classification fallback, on-device speech if available. No cloud, no uploads, ship-empty models. LiveContainer: normal app, import via Files.")
                    Text("Honest limits: SmolVLM2 256M is small and simple; 2.2B is better but slower and needs about 1.7 GB download. Apple FastVLM MLX cannot run until an MLX runtime is bundled in a future signed build. Play video with descriptions speaks scene descriptions live with ducking, no export needed. Audio-described export records the voice in short chunks with stall detection, default-voice fallback and skip-not-fail, so one stuck description no longer times out the whole export; descriptions are only as good as the scene descriptions, long descriptions may start a little late so they never overlap, and long videos take a while to export. Not yet verified on device until Charlie tests it.")
                }
            }.navigationTitle("Scene Descriptus")
            .fileImporter(isPresented: $importing, allowedContentTypes: Self.videoTypes) { r in
                switch r {
                case .success(let url): Task { await m.describe(url: url) }
                case .failure(let e): m.announce("Import failed: \(e.localizedDescription) Try Import video from Photos instead.")
                }
            }
            .photosPicker(isPresented: $pickingPhoto, selection: $photoItem, matching: .videos)
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                m.announce("Importing video from Photos. Copying it into Scene Descriptus.")
                Task {
                    do {
                        guard let movie = try await item.loadTransferable(type: MovieFile.self) else { m.announce("Import from Photos failed: no video file was returned."); return }
                        await m.describe(url: movie.url)
                    } catch { m.announce("Import from Photos failed: \(error.localizedDescription)") }
                }
            }
            .sheet(isPresented: $exporting) {
                NavigationStack { ScrollView { Text(exportText).textSelection(.enabled).padding() }
                    .navigationTitle("Export")
                    .toolbar { ShareLink(item: exportText) { Text("Share") } } }
            }
        }
    }
}

extension ContentView {
    // Broad on purpose: inside LiveContainer some MP4/MOV files report a
    // generic type and were greyed out / unselectable with only .movie.
    // .data makes every file selectable; describe() validates by reading it.
    static var videoTypes: [UTType] {
        var types: [UTType] = [.movie, .video, .mpeg4Movie, .quickTimeMovie, .audiovisualContent, .data]
        for ext in ["mp4", "mov", "m4v", "mkv", "webm", "avi", "mpg", "mpeg", "3gp"] {
            if let t = UTType(filenameExtension: ext) { types.append(t) }
        }
        return types
    }
}

struct MovieFile: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in SentTransferredFile(movie.url) } importing: { received in
            let dest = FileManager.default.temporaryDirectory.appendingPathComponent(received.file.lastPathComponent)
            if FileManager.default.fileExists(atPath: dest.path) { try? FileManager.default.removeItem(at: dest) }
            try FileManager.default.copyItem(at: received.file, to: dest)
            return MovieFile(url: dest)
        }
    }
}
