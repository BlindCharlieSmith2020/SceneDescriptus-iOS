import Foundation
import UIKit

struct DeviceCheck {
    var ramGB: Double; var ios: Double; var freeMB: Double; var model: String
    var summary: String { "Device check: \(model), iOS \(ios), \(String(format:"%.1f",ramGB)) GB RAM, \(Int(freeMB)) MB free storage. Chip class is inferred from device model; exact chip name is not exposed to apps." }
    static func current() -> DeviceCheck {
        var sys = utsname(); uname(&sys)
        let machine = withUnsafePointer(to: &sys.machine) { $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) } }
        let free = (try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())[.systemFreeSize] as? NSNumber)?.doubleValue ?? 0
        let parts = UIDevice.current.systemVersion.split(separator: ".")
        let ios = Double(parts.first ?? "0")! + (parts.count > 1 ? (Double(parts[1]) ?? 0) / 10 : 0)
        return DeviceCheck(ramGB: Double(ProcessInfo.processInfo.physicalMemory)/1_073_741_824,
                           ios: ios, freeMB: free/1_048_576, model: machine)
    }
}

@MainActor final class ModelDownloader: ObservableObject {
    @Published var progress: [String: Double] = [:]
    @Published var downloaded: Set<String> = []
    @Published var message = "No model downloaded. Ship-empty: download SmolVLM2 GGUF to describe frames with the bundled llama.cpp runtime, or Apple Vision fallback stays active."
    var announce: (String) -> Void = { _ in }
    private var jobs: [String: Task<Void, Never>] = [:]
    var modelsDir: URL { let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Models"); try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); return d }
    func modelDir(_ e: ModelEntry) -> URL { modelsDir.appendingPathComponent(e.id) }
    func isComplete(_ e: ModelEntry) -> Bool {
        e.files.allSatisfy { f in
            let p = modelDir(e).appendingPathComponent(f.path).path
            let size = (try? FileManager.default.attributesOfItem(atPath: p)[.size] as? NSNumber)?.int64Value
            return size == f.bytes
        }
    }
    func refresh() { downloaded = Set(modelCatalog.filter { isComplete($0) }.map(\.id)) }
    func download(_ e: ModelEntry) {
        let check = DeviceCheck.current()
        let verdict = modelVerdict(e, ramGB: check.ramGB, ios: check.ios, freeMB: check.freeMB)
        message = "\(check.summary) \(verdict) Downloading \(e.name): \(e.files.count) files, \(e.sizeMB) MB total. Note: \(e.runtime)."
        announce(message)
        jobs[e.id]?.cancel()
        jobs[e.id] = Task { await self.run(e) }
    }
    private func run(_ e: ModelEntry) async {
        var done: Int64 = 0; var lastSpoken = -1
        do {
            for (i, f) in e.files.enumerated() {
                try Task.checkCancellation()
                let dest = modelDir(e).appendingPathComponent(f.path)
                let existing = (try? FileManager.default.attributesOfItem(atPath: dest.path)[.size] as? NSNumber)?.int64Value
                if existing == f.bytes { done += f.bytes; continue }
                guard let url = URL(string: f.url) else { throw NSError(domain: "SceneDescriptus", code: 1, userInfo: [NSLocalizedDescriptionKey: "Bad catalogue URL for \(f.path)"]) }
                message = "Downloading \(e.name), file \(i + 1) of \(e.files.count): \(f.path)"
                let (tmp, response) = try await URLSession.shared.download(from: url)
                if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                    throw NSError(domain: "SceneDescriptus", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Server returned \(http.statusCode) for \(f.path)"])
                }
                try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? FileManager.default.removeItem(at: dest)
                try FileManager.default.moveItem(at: tmp, to: dest)
                let size = (try? FileManager.default.attributesOfItem(atPath: dest.path)[.size] as? NSNumber)?.int64Value ?? -1
                guard size == f.bytes else {
                    throw NSError(domain: "SceneDescriptus", code: 2, userInfo: [NSLocalizedDescriptionKey: "\(f.path) size mismatch: got \(size) bytes, expected \(f.bytes). It may be an error page, not the model file."])
                }
                done += f.bytes
                let pct = Int(Double(done) / Double(e.totalBytes) * 100)
                progress[e.id] = Double(done) / Double(e.totalBytes)
                message = "Downloading \(e.name), \(pct) percent, file \(i + 1) of \(e.files.count) done."
                if pct / 10 != lastSpoken / 10 { lastSpoken = pct; announce(message) }
            }
            progress[e.id] = 1; refresh()
            message = "\(e.name) download complete and verified: \(e.files.count) files, \(e.sizeMB) MB. " + (e.id.contains("gguf") ? "Import a video and this model will describe its frames with the bundled llama.cpp runtime." : "This is an MLX model and the MLX runtime is not bundled, so it cannot describe frames yet; download the SmolVLM2 GGUF model for in-app description, or Apple Vision fallback stays active.")
            announce(message)
        } catch is CancellationError {
            message = "Paused \(e.name). Completed files are kept; resume skips them."
            announce(message)
        } catch {
            message = "Download error for \(e.name): \(error.localizedDescription)"
            announce(message)
        }
    }
    func pause(_ e: ModelEntry) { jobs[e.id]?.cancel() }
    func resume(_ e: ModelEntry) { download(e) }
    func delete(_ e: ModelEntry) {
        jobs[e.id]?.cancel()
        try? FileManager.default.removeItem(at: modelDir(e))
        downloaded.remove(e.id); progress[e.id] = nil
        message = "Deleted \(e.name). Apple Vision fallback active."; announce(message)
    }
}
