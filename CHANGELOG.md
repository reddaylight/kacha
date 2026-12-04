# Changelog

All notable changes to **Kacha** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.0] - 2026-12-04

### Added
- **Native macOS Capture & Annotation (`ScreenCaptureKit`)**: Smart window snapping on hover, pixel magnifier loupe, vector annotations (rectangle, ellipse, arrow, line, freehand, highlighter, sequential step badges, inline text, mosaic, Gaussian blur), undo/redo, keyboard 1px nudge, and high-DPI Retina rendering.
- **Floating Pin Engine**: Always-on-top across Spaces, scroll-to-zoom, `⌥`+scroll opacity control, double-click collapse, rotation/flip/grayscale, click-through tracing mode, clipboard image & text-to-pin card conversion, and direct in-place translation replacement on pinned windows.
- **Offline Apple Vision OCR & Barcode Suite**: Multi-language offline text recognition (`zh-Hans`, `zh-Hant`, `en-US`, `ja-JP`, `ko-KR`) plus QR code & industrial barcode detection.
- **Zero-Paywall AI Pro Workspace (BYOK + Local Ollama)**: Unified multimodal client supporting OpenAI-compatible APIs (GPT-4o, DeepSeek, Qwen-VL, SiliconFlow, OpenRouter), Google Gemini, Anthropic Claude, and 100% offline Ollama vision models:
  - Screenshot AI Translation with side-by-side comparison and automatic background-sampled **in-place text replacement**.
  - Document Recognition to structured Markdown & Word-ready `.doc`.
  - Table Recognition with visual grid preview, CSV export, Markdown table, and Excel-ready TSV clipboard copy.
  - Math Formula Recognition to clean LaTeX.
  - **Ask Screenshot AI Copilot**: multi-turn Q&A directly on any screenshot.
- **Local Content-Aware Smart Eraser**: Pure local Telea boundary propagation + SOR harmonic diffusion inpainting engine to remove text/watermarks and reconstruct smooth backgrounds without cloud upload.
- **Real-Time Long Scrolling Screenshot**: Click-through capture frame with live stitched preview supporting vertical & horizontal scrolling and automatic sticky-header skipping.
- **Pro Screen Recorder & Dual-Handle Middle-Cut Editor**: Hardware-accelerated H.264 region capture with real-time **Keystroke HUD**, **Mouse Click Ripples**, draggable circular **Webcam PiP**, dual-handle trim + middle-segment cut, playback speed control, and export to 2-pass palette GIF, native animated WebP, APNG, and MP4.
- **Innovations Beyond PixPin**:
  - **One-Click Privacy Auto-Redaction**: Detects API Keys, JWTs, emails, phone numbers, IPv4, Chinese ID cards, Luhn-verified bank cards, and custom regexes automatically.
  - **CleanShot-Style Beautification Studio**: 7 presets, aspect ratios, macOS window chrome, corner radius, soft ambient shadow, and custom watermark.
  - **Developer Color Inspector**: Live conversion to HEX, RGB, HSL, CSS Color 4 `OKLCH`, nearest **Tailwind CSS** token, and SwiftUI `Color`.
  - **Visual Pin Diff Comparator**: Split curtain slider, pixel heatmap highlight, and onion-skin overlay between any two pinned screenshots.
  - **OCR-Indexed History Library**: Background offline OCR indexing for instant full-text screenshot search.
  - **Open Vendor-Free Config Sync**: Local/Git folder, iCloud Drive, and WebDAV sync with automatic secret stripping by default.
