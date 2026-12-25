import Foundation
struct ModelFile: Codable, Hashable { var path: String; var url: String; var bytes: Int64 }
struct ModelEntry: Identifiable, Codable {
    var id: String; var name: String; var minRAMGB: Double; var minIOS: Double
    var runtime: String; var note: String; var recommended: Bool; var files: [ModelFile]
    var totalBytes: Int64 { files.reduce(0) { $0 + $1.bytes } }
    var sizeMB: Int { Int((Double(totalBytes)/1_048_576).rounded()) }
}
let modelCatalog: [ModelEntry] = [
    .init(id:"smolvlm2-256m-gguf", name:"SmolVLM2 256M Video Instruct GGUF", minRAMGB:4, minIOS:16, runtime:"llama.cpp GGUF (runtime not yet bundled)", note:"Smallest. Model + vision projector (mmproj). Basic captions.", recommended:true, files: [
        .init(path:"LICENSE", url:"https://huggingface.co/jc-builds/SmolVLM2-256M-Video-Instruct-GGUF/resolve/main/LICENSE", bytes:11358),
        .init(path:"NOTICE", url:"https://huggingface.co/jc-builds/SmolVLM2-256M-Video-Instruct-GGUF/resolve/main/NOTICE", bytes:278),
        .init(path:"README.md", url:"https://huggingface.co/jc-builds/SmolVLM2-256M-Video-Instruct-GGUF/resolve/main/README.md", bytes:2870),
        .init(path:"SmolVLM2-256M-Video-Instruct-Q4_K_M.gguf", url:"https://huggingface.co/jc-builds/SmolVLM2-256M-Video-Instruct-GGUF/resolve/main/SmolVLM2-256M-Video-Instruct-Q4_K_M.gguf", bytes:131234304),
        .init(path:"haplo.json", url:"https://huggingface.co/jc-builds/SmolVLM2-256M-Video-Instruct-GGUF/resolve/main/haplo.json", bytes:1765),
        .init(path:"mmproj-SmolVLM2-256M-Video-Instruct-Q8_0.gguf", url:"https://huggingface.co/jc-builds/SmolVLM2-256M-Video-Instruct-GGUF/resolve/main/mmproj-SmolVLM2-256M-Video-Instruct-Q8_0.gguf", bytes:103771616),
    ]),
    .init(id:"fastvlm-05b-mlx-q4", name:"Apple FastVLM 0.5B MLX q4", minRAMGB:4, minIOS:17, runtime:"MLX + CoreML vision (runtime not yet bundled)", note:"Better captions. Includes CoreML vision tower.", recommended:false, files: [
        .init(path:"LICENSE", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/LICENSE", bytes:2760),
        .init(path:"LICENSE_MODEL", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/LICENSE_MODEL", bytes:5815),
        .init(path:"README.md", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/README.md", bytes:4010),
        .init(path:"added_tokens.json", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/added_tokens.json", bytes:80),
        .init(path:"chat_template.jinja", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/chat_template.jinja", bytes:328),
        .init(path:"config.json", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/config.json", bytes:1452),
        .init(path:"fastvithd.mlpackage/Data/com.apple.CoreML/model.mlmodel", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/fastvithd.mlpackage/Data/com.apple.CoreML/model.mlmodel", bytes:323557),
        .init(path:"fastvithd.mlpackage/Data/com.apple.CoreML/weights/weight.bin", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/fastvithd.mlpackage/Data/com.apple.CoreML/weights/weight.bin", bytes:490786624),
        .init(path:"fastvithd.mlpackage/Manifest.json", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/fastvithd.mlpackage/Manifest.json", bytes:617),
        .init(path:"generation_config.json", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/generation_config.json", bytes:100),
        .init(path:"merges.txt", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/merges.txt", bytes:1670344),
        .init(path:"model.safetensors", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/model.safetensors", bytes:356655116),
        .init(path:"model.safetensors.index.json", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/model.safetensors.index.json", bytes:54371),
        .init(path:"preprocessor_config.json", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/preprocessor_config.json", bytes:467),
        .init(path:"processor_config.json", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/processor_config.json", bytes:670),
        .init(path:"special_tokens_map.json", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/special_tokens_map.json", bytes:367),
        .init(path:"tokenizer.json", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/tokenizer.json", bytes:11413560),
        .init(path:"tokenizer_config.json", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/tokenizer_config.json", bytes:531),
        .init(path:"vocab.json", url:"https://huggingface.co/dbaek111/fastvlm-0.5b-mlx-q4/resolve/main/vocab.json", bytes:3383407),
    ]),
    .init(id:"smolvlm-500m", name:"SmolVLM 500M Instruct", minRAMGB:6, minIOS:18, runtime:"MLX/transformers safetensors (runtime not yet bundled)", note:"Larger, slower. Safetensors + tokenizer/configs, ONNX variants excluded.", recommended:false, files: [
        .init(path:"README.md", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/README.md", bytes:9918),
        .init(path:"added_tokens.json", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/added_tokens.json", bytes:4739),
        .init(path:"chat_template.json", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/chat_template.json", bytes:516),
        .init(path:"config.json", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/config.json", bytes:7339),
        .init(path:"generation_config.json", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/generation_config.json", bytes:136),
        .init(path:"merges.txt", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/merges.txt", bytes:466391),
        .init(path:"model.safetensors", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/model.safetensors", bytes:1015025832),
        .init(path:"preprocessor_config.json", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/preprocessor_config.json", bytes:486),
        .init(path:"processor_config.json", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/processor_config.json", bytes:68),
        .init(path:"special_tokens_map.json", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/special_tokens_map.json", bytes:1069),
        .init(path:"tokenizer.json", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/tokenizer.json", bytes:3548256),
        .init(path:"tokenizer_config.json", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/tokenizer_config.json", bytes:28336),
        .init(path:"vocab.json", url:"https://huggingface.co/HuggingFaceTB/SmolVLM-500M-Instruct/resolve/main/vocab.json", bytes:800662),
    ]),
]
func modelVerdict(_ e: ModelEntry, ramGB: Double, ios: Double, freeMB: Double) -> String {
    if ios < e.minIOS { return "Not recommended: needs iOS \(e.minIOS), this device has \(ios)." }
    if ramGB < e.minRAMGB { return "Not recommended: needs about \(e.minRAMGB) GB RAM, this device has \(String(format:\"%.1f\",ramGB)) GB." }
    if freeMB < Double(e.sizeMB) * 1.5 { return "Not enough free storage: needs about \(Int(Double(e.sizeMB)*1.5)) MB free including working space." }
    return e.recommended ? "Recommended for this device." : "Should fit this device."
}
