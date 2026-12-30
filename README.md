
YouTube any length (1.3.0): paste user-provided watch/shorts/live/youtu.be link; oEmbed title/author + public captions in 5-minute chunks into timeline/export, spoken progress. No video download or sign-in/DRM bypass; no captions = loud error, import lawfully downloaded copy for Vision frame description across whole length.

1.4.0 build 6: bundled llama.cpp + libmtmd runtime (pinned 96585a55, built in CI as Vendor/llama.xcframework, statically linked). Downloaded SmolVLM2 GGUF + mmproj describes frames; MLX models download-only; Apple Vision fallback. Ship-empty models, iOS 16.4+.

1.7.0 build 13: Play video with descriptions (live spoken descriptions at cues, ducking, pause/resume/seek/stop, no export). Audio-described export voice-timeout fix: spoken-audio session, voice preflight with default-voice fallback, short-chunk rendering, stall detection instead of blind 120s timeout, heartbeat progress, retry once then skip loudly instead of failing whole export.
