Scene Descriptus iOS 1.0.0 build 1, for LiveContainer.
Import video from Files. On-device Vision OCR/classification, on-device speech if available.
Timeline spoken, SRT/VTT/TXT export. No cloud, ship-empty.
Limit: Apple Vision labels simpler than Ollama on laptop.

1.1.0 build 2: in-app model catalogue + device check (RAM/iOS/storage/device model) + downloader with spoken progress, pause/resume/delete. Catalogue: SmolVLM2 256M GGUF ~235MB, FastVLM 0.5B MLX q4 ~819MB, SmolVLM 500M ~1GB. Honest: MLX/llama inference runtime NOT bundled yet, downloaded model cannot describe frames in this build; Apple Vision fallback active. Ship-empty.
