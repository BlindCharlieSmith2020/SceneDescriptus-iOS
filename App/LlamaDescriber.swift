import Foundation
import CoreGraphics

/// Swift face of the bundled llama.cpp + libmtmd runtime (see LlamaBridge).
/// Ship-empty: no model is bundled. When Charlie has downloaded the
/// SmolVLM2 GGUF model + mmproj projector in-app, frames are described by
/// that model on-device; otherwise Apple Vision fallback is used.
final class LlamaDescriber {
    private let bridge = SDLlamaDescriber()
    private(set) var loadedModelId: String?
    private(set) var lastError: String?

    static var bundledRuntimeInfo: String { SDLlamaDescriber.bundledRuntimeInfo() }

    /// Paths of the downloaded GGUF pair for a catalogue entry, if complete.
    static func ggufPaths(for entry: ModelEntry, in modelsDir: URL) -> (model: URL, mmproj: URL)? {
        let dir = modelsDir.appendingPathComponent(entry.id)
        guard let (model, mmproj) = ggufPair(entry) else { return nil }
        let modelURL = dir.appendingPathComponent(model.path)
        let mmprojURL = dir.appendingPathComponent(mmproj.path)
        func complete(_ url: URL, _ bytes: Int64) -> Bool {
            ((try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value) == bytes
        }
        guard complete(modelURL, model.bytes), complete(mmprojURL, mmproj.bytes) else { return nil }
        return (modelURL, mmprojURL)
    }

    /// Downloaded GGUF entry to use: largest when preferLarger, else smallest.
    static func downloadedGGUFEntry(modelsDir: URL, preferLarger: Bool = true) -> ModelEntry? {
        let downloaded = runnableModelCatalog.filter { ggufPaths(for: $0, in: modelsDir) != nil }
        return preferLarger ? downloaded.max { $0.totalBytes < $1.totalBytes }
                            : downloaded.min { $0.totalBytes < $1.totalBytes }
    }

    func load(entry: ModelEntry, modelsDir: URL) -> Bool {
        if loadedModelId == entry.id, bridge.isLoaded { return true }
        guard let paths = Self.ggufPaths(for: entry, in: modelsDir) else {
            lastError = "\(entry.name) is not fully downloaded yet."
            return false
        }
        let ok = bridge.loadModel(atPath: paths.model.path, mmprojPath: paths.mmproj.path)
        lastError = ok ? nil : (bridge.errorMessage ?? "llama.cpp model load failed.")
        loadedModelId = ok ? entry.id : nil
        return ok
    }

    func describe(cgImage: CGImage, prompt: String, maxTokens: Int = 160) -> String? {
        guard let rgb = Self.rgb24(cgImage) else {
            lastError = "Could not read frame pixels for the vision model."
            return nil
        }
        let text = bridge.describeRGB(rgb.data, width: rgb.width, height: rgb.height,
                                      prompt: prompt, maxTokens: maxTokens)
        lastError = text == nil ? (bridge.errorMessage ?? "Vision model failed on this frame.") : nil
        return text
    }

    func unload() { bridge.unload(); loadedModelId = nil }

    /// Packed RGB24 bytes for mtmd_bitmap_init.
    static func rgb24(_ image: CGImage) -> (data: Data, width: Int, height: Int)? {
        let width = image.width, height = image.height
        guard width > 0, height > 0 else { return nil }
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let ctx = CGContext(data: &pixels, width: width, height: height,
                                  bitsPerComponent: 8, bytesPerRow: width * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        var rgb = Data(capacity: width * height * 3)
        for i in stride(from: 0, to: pixels.count, by: 4) {
            rgb.append(pixels[i]); rgb.append(pixels[i + 1]); rgb.append(pixels[i + 2])
        }
        return (rgb, width, height)
    }
}
