import Foundation
struct ModelFile: Codable, Hashable, Sendable { var path: String; var url: String; var bytes: Int64 }
struct ModelEntry: Identifiable, Codable, Sendable {
    var id: String; var name: String; var minRAMGB: Double; var minIOS: Double
    var runtime: String; var note: String; var recommended: Bool; var files: [ModelFile]
    var totalBytes: Int64 { files.reduce(0) { $0 + $1.bytes } }
    var sizeMB: Int { Int((Double(totalBytes)/1_048_576).rounded()) }
}
let smolVLM2Entry: ModelEntry = ModelEntry(id:"smolvlm2-256m-gguf", name:"SmolVLM2 256M Video Instruct GGUF", minRAMGB:4, minIOS:16, runtime:"llama.cpp GGUF, runtime bundled in this app", note:"Smallest. Model + vision projector (mmproj). Runs in this app with the bundled llama.cpp runtime once downloaded.", recommended:true, files: [
        ModelFile(path:"LICENSE", url:"https://huggingface.co/jc-builds/SmolVLM2-256M-Video-Instruct-GGUF/resolve/main/LICENSE", bytes:11358),
        ModelFile(path:"NOTICE", url:"https://huggingface.co/jc-builds/SmolVLM2-256M-Video-Instruct-GGUF/resolve/main/NOTICE", bytes:278),
        ModelFile(path:"README.md", url:"https://huggingface.co/jc-builds/SmolVLM2-256M-Video-Instruct-GGUF/resolve/main/README.md", bytes:2870),
        ModelFile(path:"SmolVLM2-256M-Video-Instruct-Q4_K_M.gguf", url:"https://huggingface.co/jc-builds/SmolVLM2-256M-Video-Instruct-GGUF/resolve/main/SmolVLM2-256M-Video-Instruct-Q4_K_M.gguf", bytes:131234304),
        ModelFile(path:"haplo.json", url:"https://huggingface.co/jc-builds/SmolVLM2-256M-Video-Instruct-GGUF/resolve/main/haplo.json", bytes:1765),
        ModelFile(path:"mmproj-SmolVLM2-256M-Video-Instruct-Q8_0.gguf", url:"https://huggingface.co/jc-builds/SmolVLM2-256M-Video-Instruct-GGUF/resolve/main/mmproj-SmolVLM2-256M-Video-Instruct-Q8_0.gguf", bytes:103771616),
    ])

let smolVLM22Entry: ModelEntry = ModelEntry(id:"smolvlm2-22b-gguf", name:"SmolVLM2 2.2B Instruct GGUF, larger model", minRAMGB:8, minIOS:17, runtime:"llama.cpp GGUF, runtime bundled in this app", note:"Larger, better descriptions, slower. Model Q4_K_M + vision projector mmproj Q8_0, about 1.7 GB download. Runs in this app with the bundled llama.cpp runtime once downloaded. This is the larger runnable model; Apple FastVLM MLX below still cannot run yet.", recommended:false, files: [
        ModelFile(path:"README.md", url:"https://huggingface.co/ggml-org/SmolVLM2-2.2B-Instruct-GGUF/resolve/main/README.md", bytes:271),
        ModelFile(path:"SmolVLM2-2.2B-Instruct-Q4_K_M.gguf", url:"https://huggingface.co/ggml-org/SmolVLM2-2.2B-Instruct-GGUF/resolve/main/SmolVLM2-2.2B-Instruct-Q4_K_M.gguf", bytes:1112602656),
        ModelFile(path:"mmproj-SmolVLM2-2.2B-Instruct-Q8_0.gguf", url:"https://huggingface.co/ggml-org/SmolVLM2-2.2B-Instruct-GGUF/resolve/main/mmproj-SmolVLM2-2.2B-Instruct-Q8_0.gguf", bytes:592523200),
    ])
let fastVLMEntry: ModelEntry = ModelEntry(id:"fastvlm-05b-mlx-q4", name:"Apple FastVLM 0.5B MLX q4", minRAMGB:4, minIOS:17, runtime:"MLX + CoreML vision (MLX runtime not bundled; download only)", note:"Better captions. Includes CoreML vision tower.", recommended:false, files: [
        ModelFile(path:"LICENSE", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/LICENSE", bytes:2760),
        ModelFile(path:"LICENSE_MODEL", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/LICENSE_MODEL", bytes:5815),
        ModelFile(path:"README.md", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/README.md", bytes:4010),
        ModelFile(path:"added_tokens.json", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/added_tokens.json", bytes:80),
        ModelFile(path:"chat_template.jinja", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/chat_template.jinja", bytes:328),
        ModelFile(path:"config.json", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/config.json", bytes:1452),
        ModelFile(path:"fastvithd.mlpackage/Data/com.apple.CoreML/model.mlmodel", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/fastvithd.mlpackage/Data/com.apple.CoreML/model.mlmodel", bytes:323557),
        ModelFile(path:"fastvithd.mlpackage/Data/com.apple.CoreML/weights/weight.bin", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/fastvithd.mlpackage/Data/com.apple.CoreML/weights/weight.bin", bytes:490786624),
        ModelFile(path:"fastvithd.mlpackage/Manifest.json", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/fastvithd.mlpackage/Manifest.json", bytes:617),
        ModelFile(path:"generation_config.json", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/generation_config.json", bytes:100),
        ModelFile(path:"merges.txt", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/merges.txt", bytes:1670344),
        ModelFile(path:"model.safetensors", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/model.safetensors", bytes:356655116),
        ModelFile(path:"model.safetensors.index.json", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/model.safetensors.index.json", bytes:54371),
        ModelFile(path:"preprocessor_config.json", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/preprocessor_config.json", bytes:467),
        ModelFile(path:"processor_config.json", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/processor_config.json", bytes:670),
        ModelFile(path:"special_tokens_map.json", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/special_tokens_map.json", bytes:367),
        ModelFile(path:"tokenizer.json", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/tokenizer.json", bytes:11413560),
        ModelFile(path:"tokenizer_config.json", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/tokenizer_config.json", bytes:531),
        ModelFile(path:"vocab.json", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/vocab.json", bytes:3383407),
    ])
let smolVLM500Entry: ModelEntry = ModelEntry(id:"smolvlm-500m", name:"SmolVLM 500M Instruct", minRAMGB:6, minIOS:18, runtime:"MLX/transformers safetensors (MLX runtime not bundled; download only)", note:"Larger, slower. Safetensors + tokenizer/configs, ONNX variants excluded.", recommended:false, files: [
        ModelFile(path:"README.md", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/README.md", bytes:9918),
        ModelFile(path:"added_tokens.json", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/added_tokens.json", bytes:4739),
        ModelFile(path:"chat_template.json", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/chat_template.json", bytes:516),
        ModelFile(path:"config.json", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/config.json", bytes:7339),
        ModelFile(path:"generation_config.json", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/generation_config.json", bytes:136),
        ModelFile(path:"merges.txt", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/merges.txt", bytes:466391),
        ModelFile(path:"model.safetensors", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/model.safetensors", bytes:1015025832),
        ModelFile(path:"preprocessor_config.json", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/preprocessor_config.json", bytes:486),
        ModelFile(path:"processor_config.json", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/processor_config.json", bytes:68),
        ModelFile(path:"special_tokens_map.json", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/special_tokens_map.json", bytes:1069),
        ModelFile(path:"tokenizer.json", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/tokenizer.json", bytes:3548256),
        ModelFile(path:"tokenizer_config.json", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/tokenizer_config.json", bytes:28336),
        ModelFile(path:"vocab.json", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/vocab.json", bytes:800662),
    ])
let modelCatalog: [ModelEntry] = [smolVLM2Entry, smolVLM22Entry, fastVLMEntry, smolVLM500Entry]
/// Entries the bundled llama.cpp runtime can actually run (GGUF pair).
let runnableModelCatalog: [ModelEntry] = modelCatalog.filter { ggufPair($0) != nil }
/// Entries with no bundled runtime yet. Downloading these cannot describe
/// frames; they are kept separate so they never look like equal options.
let downloadOnlyModelCatalog: [ModelEntry] = modelCatalog.filter { ggufPair($0) == nil }
func modelVerdict(_ e: ModelEntry, ramGB: Double, ios: Double, freeMB: Double) -> String {
    if ios < e.minIOS { return "Not recommended: needs iOS \(e.minIOS), this device has \(ios)." }
    if ramGB < e.minRAMGB { return "Not recommended: needs about \(e.minRAMGB) GB RAM, this device has \(String(format:"%.1f",ramGB)) GB." }
    if freeMB < Double(e.sizeMB) * 1.5 { return "Not enough free storage: needs about \(Int(Double(e.sizeMB)*1.5)) MB free including working space." }
    return e.recommended ? "Recommended for this device." : "Should fit this device."
}

/// The (model, mmproj) GGUF pair for an entry, if it has one. Only GGUF
/// entries can run with the bundled llama.cpp runtime; MLX entries return nil.
func ggufPair(_ e: ModelEntry) -> (model: ModelFile, mmproj: ModelFile)? {
    let ggufs = e.files.filter { $0.path.hasSuffix(".gguf") }
    guard let model = ggufs.first(where: { !$0.path.lowercased().contains("mmproj") }),
          let mmproj = ggufs.first(where: { $0.path.lowercased().contains("mmproj") }) else { return nil }
    return (model, mmproj)
}
