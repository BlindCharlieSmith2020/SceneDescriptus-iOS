import Foundation
import UIKit

struct DeviceCheck {
    var ramGB: Double; var ios: Double; var freeMB: Double; var model: String
    var summary: String { "Device check: \(model), iOS \(ios), \(String(format:"%.1f",ramGB)) GB RAM, \(Int(freeMB)) MB free storage. Chip class is inferred from device model; exact chip name is not exposed to apps." }
    static func current() -> DeviceCheck {
        var sys = utsname(); uname(&sys)
        let machine = withUnsafePointer(to: &sys.machine) { $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) } }
        let free = (try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())[.systemFreeSize] as? NSNumber)?.doubleValue ?? 0
        return DeviceCheck(ramGB: Double(ProcessInfo.processInfo.physicalMemory)/1_073_741_824,
                           ios: Double(UIDevice.current.systemVersion) ?? 0,
                           freeMB: free/1_048_576, model: machine)
    }
}

@MainActor final class ModelDownloader: NSObject, ObservableObject, URLSessionDownloadDelegate {
    @Published var progress: [String: Double] = [:]
    @Published var downloaded: Set<String> = []
    @Published var message = "No model downloaded. Ship-empty: Apple Vision fallback is active."
    private var tasks: [String: URLSessionDownloadTask] = [:]
    private var resumeData: [String: Data] = [:]
    private var lastSpoken: [String: Int] = [:]
    var announce: (String) -> Void = { _ in }
    private lazy var session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
    var modelsDir: URL { let d = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Models"); try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true); return d }
    func refresh() {
        downloaded = Set(modelCatalog.filter { FileManager.default.fileExists(atPath: modelsDir.appendingPathComponent($0.id).path) }.map(\.id))
    }
    func download(_ e: ModelEntry) {
        guard let url = URL(string: e.url) else { message = "Error: bad catalogue URL for \(e.name)."; announce(message); return }
        let check = DeviceCheck.current()
        let verdict = modelVerdict(e, ramGB: check.ramGB, ios: check.ios, freeMB: check.freeMB)
        message = "\(check.summary) \(verdict) Downloading \(e.name), about \(e.sizeMB) MB. Note: \(e.runtime). Until that runtime is bundled, descriptions use Apple Vision fallback."
        announce(message)
        let task = session.downloadTask(with: url); tasks[e.id] = task; task.resume()
    }
    func pause(_ e: ModelEntry) {
        tasks[e.id]?.cancel(byProducingResumeData: { [weak self] data in
            Task { @MainActor in self?.resumeData[e.id] = data; self?.message = "Paused \(e.name)."; self?.announce(self?.message ?? "") }
        })
    }
    func resume(_ e: ModelEntry) {
        if let data = resumeData[e.id] { let t = session.downloadTask(withResumeData: data); tasks[e.id] = t; t.resume(); message = "Resuming \(e.name)."; announce(message) }
        else { download(e) }
    }
    func delete(_ e: ModelEntry) {
        try? FileManager.default.removeItem(at: modelsDir.appendingPathComponent(e.id))
        downloaded.remove(e.id); progress[e.id] = nil
        message = "Deleted \(e.name). Apple Vision fallback active."; announce(message)
    }
    nonisolated func urlSession(_ s: URLSession, downloadTask: URLSessionDownloadTask, didWriteData: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let pct = Int(Double(totalBytesWritten)/Double(totalBytesExpectedToWrite)*100)
        Task { @MainActor in
            // id unknown from task alone in this simple framework; report generic progress
            self.message = "Downloading model, \(pct) percent."
            if pct % 10 == 0 { self.announce(self.message) }
        }
    }
    nonisolated func urlSession(_ s: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        Task { @MainActor in self.message = "Model download finished. Runtime integration pending; Apple Vision fallback remains active until MLX or llama runtime ships."; self.announce(self.message); self.refresh() }
    }
    nonisolated func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error { Task { @MainActor in self.message = "Download error: \(error.localizedDescription)"; self.announce(self.message) } }
    }
}
