import Foundation

struct RuntimeEntry: Identifiable {
    var id: String; var name: String; var url: String; var note: String; var executableCode: Bool
}
let runtimeCatalog: [RuntimeEntry] = [
    RuntimeEntry(id:"mlx-swift", name:"MLX Swift runtime source and dependencies", url:"https://github.com/ml-explore/mlx-swift/archive/refs/heads/main.zip", note:"For FastVLM/SmolVLM MLX. iOS cannot install or run downloaded unsigned executable code; MLX must be bundled and signed in the IPA at build time. This downloads the dependency archive into the app for inspection/future signed build.", executableCode:true),
    RuntimeEntry(id:"mlx-swift-lm", name:"MLX Swift LM/VLM dependencies", url:"https://github.com/ml-explore/mlx-swift-lm/archive/refs/heads/main.zip", note:"Vision-language model layer for MLX. Same iOS signing limit: bundle at build time, models/tokenizers download in-app.", executableCode:true),
    RuntimeEntry(id:"llama-cpp", name:"llama.cpp runtime source b13721", url:"https://github.com/ggml-org/llama.cpp/archive/refs/tags/b13721.zip", note:"For SmolVLM2 GGUF plus mmproj. iOS cannot run downloaded unsigned native code; llama.cpp must be bundled/signed in the IPA. Archive downloads in-app for inspection/future signed build.", executableCode:true),
]

@MainActor final class RuntimeDownloader: ObservableObject {
    @Published var message = "No runtime dependency archive downloaded. Models and tokenizer/CoreML data download in-app. Executable runtimes must be signed into the IPA on iOS."
    @Published var installed: Set<String> = []
    var announce: (String) -> Void = { _ in }
    private var jobs: [String: Task<Void, Never>] = [:]
    var runtimesDir: URL { let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Runtimes"); try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); return d }
    func archiveURL(_ e: RuntimeEntry) -> URL { runtimesDir.appendingPathComponent(e.id + ".zip") }
    func refresh() { installed = Set(runtimeCatalog.filter { FileManager.default.fileExists(atPath: archiveURL($0).path) }.map(\.id)) }
    func bundledRuntimeReport() -> String {
        let frameworks = (try? FileManager.default.contentsOfDirectory(atPath: Bundle.main.bundlePath + "/Frameworks")) ?? []
        let hits = frameworks.filter { $0.lowercased().contains("mlx") || $0.lowercased().contains("llama") }
        return hits.isEmpty ? "Bundled runtime check: no MLX or llama framework is signed into this IPA yet. Apple Vision fallback active. Downloading source cannot bypass iOS code signing." : "Bundled runtime check: found \(hits.joined(separator: ", "))."
    }
    func download(_ e: RuntimeEntry) {
        message = "Downloading \(e.name). \(e.note)"; announce(message)
        jobs[e.id]?.cancel(); jobs[e.id] = Task { await run(e) }
    }
    private func run(_ e: RuntimeEntry) async {
        do {
            guard let url = URL(string: e.url) else { throw NSError(domain:"SceneDescriptus", code:1, userInfo:[NSLocalizedDescriptionKey:"Bad runtime URL for \(e.name)"]) }
            let (tmp, response) = try await URLSession.shared.download(from: url)
            if let http = response as? HTTPURLResponse, http.statusCode != 200 { throw NSError(domain:"SceneDescriptus", code:http.statusCode, userInfo:[NSLocalizedDescriptionKey:"Server returned \(http.statusCode) for \(e.name)"]) }
            let handle = try FileHandle(forReadingFrom: tmp); let magic = try handle.read(upToCount: 2) ?? Data(); try handle.close()
            guard magic == Data([0x50, 0x4B]) else { throw NSError(domain:"SceneDescriptus", code:2, userInfo:[NSLocalizedDescriptionKey:"Downloaded file is not a zip archive. Refusing to install."]) }
            let dest = archiveURL(e); try? FileManager.default.removeItem(at: dest); try FileManager.default.moveItem(at: tmp, to: dest)
            let size = (try? FileManager.default.attributesOfItem(atPath: dest.path)[.size] as? NSNumber)?.int64Value ?? 0
            refresh()
            message = "\(e.name) downloaded and installed as dependency archive, \(size / 1_048_576) MB. \(bundledRuntimeReport())"
            announce(message)
        } catch is CancellationError {
            message = "Paused \(e.name). Tap Download again to restart."; announce(message)
        } catch {
            message = "Runtime download error for \(e.name): \(error.localizedDescription)"; announce(message)
        }
    }
    func pause(_ e: RuntimeEntry) { jobs[e.id]?.cancel() }
    func delete(_ e: RuntimeEntry) { jobs[e.id]?.cancel(); try? FileManager.default.removeItem(at: archiveURL(e)); refresh(); message = "Deleted \(e.name) dependency archive."; announce(message) }
}
