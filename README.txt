Scene Descriptus iOS 1.0.0 build 1, for LiveContainer.
Import video from Files. On-device Vision OCR/classification, on-device speech if available.
Timeline spoken, SRT/VTT/TXT export. No cloud, ship-empty.
Limit: Apple Vision labels simpler than Ollama on laptop.

1.1.0 build 2: in-app model catalogue + device check (RAM/iOS/storage/device model) + downloader with spoken progress, pause/resume/delete. Catalogue: SmolVLM2 256M GGUF ~235MB, FastVLM 0.5B MLX q4 ~819MB, SmolVLM 500M ~1GB. Honest: MLX/llama inference runtime NOT bundled yet, downloaded model cannot describe frames in this build; Apple Vision fallback active. Ship-empty.
1.1.1 build 3: fixed model download. Catalogue now direct HuggingFace /resolve/main/ file URLs with exact byte sizes, multi-file sequential download, size verification per file, completed files kept on pause/resume. SmolVLM2 256M GGUF+mmproj 6 files 235,022,191 bytes (224 MB); FastVLM 0.5B MLX q4 19 files 864,304,176 bytes (824 MB); SmolVLM 500M safetensors 13 files 1,019,893,748 bytes (973 MB, ONNX excluded). iPhone 17 Pro (12GB RAM, iOS 27.4) passes all verdicts. Runtime still not bundled; Apple Vision fallback.
