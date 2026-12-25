import Foundation
struct ModelEntry: Identifiable, Codable {
    var id: String; var name: String; var sizeMB: Int; var minRAMGB: Double; var minIOS: Double
    var runtime: String; var url: String; var note: String; var recommended: Bool
}
let modelCatalog: [ModelEntry] = [
    .init(id:"smolvlm2-256m-gguf", name:"SmolVLM2 256M Video Instruct GGUF", sizeMB:235, minRAMGB:4, minIOS:16, runtime:"llama.cpp GGUF (runtime not yet bundled)", url:"https://huggingface.co/jc-builds/SmolVLM2-256M-Video-Instruct-GGUF", note:"Smallest. Basic captions, small text/counting unreliable.", recommended:true),
    .init(id:"fastvlm-05b-mlx-q4", name:"Apple FastVLM 0.5B MLX q4", sizeMB:819, minRAMGB:4, minIOS:17, runtime:"MLX + CoreML vision (runtime not yet bundled)", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4", note:"Better captions. iPhone 12 or newer class chip.", recommended:false),
    .init(id:"smolvlm-500m", name:"SmolVLM 500M", sizeMB:1020, minRAMGB:6, minIOS:18, runtime:"MLX (runtime not yet bundled)", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct", note:"Larger, slower. iPhone 15 class or M-series iPad.", recommended:false),
]
func modelVerdict(_ e: ModelEntry, ramGB: Double, ios: Double, freeMB: Double) -> String {
    if ios < e.minIOS { return "Not recommended: needs iOS \(e.minIOS), this device has \(ios)." }
    if ramGB < e.minRAMGB { return "Not recommended: needs about \(e.minRAMGB) GB RAM, this device has \(String(format:"%.1f",ramGB)) GB." }
    if freeMB < Double(e.sizeMB) * 1.5 { return "Not enough free storage: needs about \(Int(Double(e.sizeMB)*1.5)) MB free including working space." }
    return e.recommended ? "Recommended for this device." : "Should fit this device."
}
