<div align="center">
  <a href="https://github.com/reddaylight/kacha/releases">
    <img src="docs/images/social-preview.png" alt="Kacha — Open-Source Native macOS Screenshot, Pin, OCR, AI Pro & Screen Recorder" width="100%" />
  </a>

  <br />
  <br />

  <h1>Kacha（咔嚓）</h1>
  <p><strong>Ultra-lightweight (4.2 MB) native macOS screenshot, pin, offline OCR, zero-paywall AI Pro suite &amp; Pro screen recorder — standing on the shoulders of PixPin, Snipaste, CleanShot X &amp; Shottr.</strong></p>

  <p>
    <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a>
  </p>

  <p>
    <a href="https://github.com/reddaylight/kacha/releases"><img src="https://img.shields.io/github/v/release/reddaylight/kacha?style=flat-square&color=6366f1&label=Release" alt="Release" /></a>
    <a href="https://github.com/reddaylight/kacha/releases"><img src="https://img.shields.io/github/downloads/reddaylight/kacha/total?style=flat-square&color=10b981&label=Downloads" alt="Downloads" /></a>
    <a href="https://github.com/reddaylight/kacha/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/reddaylight/kacha/ci.yml?style=flat-square&label=CI" alt="CI" /></a>
    <img src="https://img.shields.io/badge/platform-macOS%2014%2B%20(Native%20Swift)-06b6d4?style=flat-square" alt="macOS 14+ Native Swift" />
    <img src="https://img.shields.io/badge/3rd--party%20deps-0-8b5cf6?style=flat-square" alt="Zero Dependencies" />
    <img src="https://img.shields.io/badge/license-MIT-34d399?style=flat-square" alt="MIT License" />
  </p>

  <p>
    <a href="#quick-install"><strong>Download</strong></a> ·
    <a href="#why-kacha"><strong>Why Kacha?</strong></a> ·
    <a href="#key-highlights"><strong>Highlights</strong></a> ·
    <a href="#shortcuts"><strong>Shortcuts</strong></a> ·
    <a href="#architecture"><strong>Architecture</strong></a>
  </p>
</div>

---

## Why Kacha?

**PixPin** is an awesome all-in-one screenshot tool, yet its best productivity features — AI translation with in-place replacement, document/table/LaTeX recognition, smart content-aware erase, keystroke/webcam recording overlays, dual-handle middle-cut timeline trimming, PDF export, and multi-device sync — are locked behind a closed-source **Pro paywall** (and several recording enhancements aren't even available on macOS).

**Kacha（咔嚓）** reimagines this entire workflow from scratch in **100% native Swift** (`ScreenCaptureKit` + `Apple Vision` + `CoreImage` + `AVFoundation`), with **zero third-party dependencies**, **zero telemetry**, **no subscription wall**, and developer-grade innovations on top:

| Capability | PixPin Free | PixPin Pro (Paid) | **Kacha (Open Source)** |
| :--- | :---: | :---: | :--- |
| **Smart Window Snap & Vector Annotations** | ✅ | ✅ | ✅ Native Retina vector overlay (rect, ellipse, arrow, step badges, text, mosaic, blur, undo/redo) |
| **Always-on-Top Pin Windows** | ✅ | ✅ | ✅ Scroll zoom, `⌥`+scroll opacity, collapse, rotate/flip/grayscale, **click-through**, clipboard text-to-pin |
| **Scrolling Long Screenshot** | ✅ | ✅ | ✅ Real-time vertical &amp; horizontal stitching with automatic sticky-header skipping |
| **Offline OCR &amp; QR / Industrial Barcodes** | Basic | Barcode Pro | ✅ Local **Apple Vision** multi-language OCR (`zh/en/ja/ko`) + QR/barcode scanner |
| **Screenshot AI Translate (In-Place Replacement)** | ❌ | 💰 Paid | ✅ **Free via BYOK / Local Ollama** — auto-samples background color &amp; overlays directly on image/pin |
| **Document → Markdown / Word (`.doc`)** | ❌ | 💰 Paid | ✅ **Free via BYOK / Local Ollama** |
| **Table → CSV / Excel (TSV) / Markdown** | ❌ | 💰 Paid | ✅ **Free via BYOK / Local Ollama** + visual table grid preview |
| **Math Formula → LaTeX** | ❌ | 💰 Paid | ✅ **Free via BYOK / Local Ollama** |
| **Smart Content-Aware Eraser** | ❌ | 💰 Paid | ✅ **100% Local Harmonic Inpainting Engine** — no cloud upload, instant watermark/text removal |
| **Keystroke HUD, Mouse Click Ripples &amp; Webcam PiP** | ❌ | 💰 Win-only Pro | ✅ **Native on macOS!** GPU-composited into H.264 recordings |
| **Dual-Handle + Middle-Cut Trimmer (GIF/WebP/APNG/MP4)** | Basic | 💰 Paid | ✅ Cut start/end **and** remove middle mistakes, speed `0.5x–3x`, 2-pass palette GIF &amp; native WebP/APNG |
| **Lossless High-DPI PDF Export &amp; Config Sync** | ❌ | 💰 Paid | ✅ Native PDF export + open **Local/Git Folder, iCloud Drive &amp; WebDAV** sync |
| **🚀 Innovation: One-Click Privacy Auto-Redact** | ❌ | ❌ | ✅ Auto-detects &amp; masks API keys (`sk-`, `AIza`, `ghp_`, `AKIA`), JWTs, emails, phones, IPs, IDs &amp; Luhn bank cards |
| **🚀 Innovation: Ask Screenshot AI Copilot** | ❌ | ❌ | ✅ Multi-turn chat directly on any screenshot (explain errors/code, summarize, extract tasks) |
| **🚀 Innovation: CleanShot-Style Beautifier** | ❌ | ❌ | ✅ 7 gradient/minimal presets, aspect ratios (`16:9`/`4:3`/`1:1`), macOS titlebar chrome, shadows &amp; watermark |
| **🚀 Innovation: Developer Color Inspector** | HEX only | HEX only | ✅ Real-time loupe converting to `HEX`, `RGB`, `HSL`, CSS **`OKLCH`**, nearest **`Tailwind`** token &amp; `SwiftUI` |
| **🚀 Innovation: Visual Pin Diff Mode** | ❌ | ❌ | ✅ Compare any two pinned screenshots via **Split Curtain Slider**, **Pixel Diff Heatmap**, or **Onion Skin** |
| **🚀 Innovation: OCR-Indexed History Search** | ❌ | ❌ | ✅ Background offline OCR indexing — search past screenshots by any text inside them |

---

## Quick Install

### One-Line macOS Installer (Recommended)

Automatically downloads the latest release for Apple Silicon, installs to `/Applications/Kacha.app`, clears macOS quarantine flags (`xattr -cr`) so Gatekeeper won't block unsigned open-source builds, and launches Kacha:

```bash
curl -fsSL https://raw.githubusercontent.com/reddaylight/kacha/main/scripts/install-mac.sh | bash
```

### Manual `.dmg` / `.zip` Install

1. Download `Kacha-*-arm64.dmg` from **[GitHub Releases](https://github.com/reddaylight/kacha/releases)** and drag **Kacha.app** to **Applications**.
2. If macOS warns *"unverified developer"* or *"damaged"* (standard for unnotarized open-source apps), run once in Terminal:
   ```bash
   xattr -cr /Applications/Kacha.app
   ```
3. Launch **Kacha** (lives cleanly in your top Menu Bar). On first capture (`⌘⇧A`), grant **Screen Recording** permission in *System Settings → Privacy &amp; Security → Screen Recording*.

> Optional: `brew install ffmpeg` enables ultra-crisp 2-pass palette GIFs &amp; fast MP4 middle-cut splicing (native macOS `AVFoundation` + `ImageIO` handles WebP, APNG, GIF &amp; MP4 out of the box even without ffmpeg).

---

## Key Highlights

### 1. BYOK &amp; 100% Local Ollama AI Engine (Zero Lock-In)
Open **Menu Bar → Preferences (`⌘,`) → AI Engine (Pro)** to connect any vision model you already own:
- **OpenAI Compatible**: GPT-4o / DeepSeek / Qwen2.5-VL (DashScope) / SiliconFlow / OpenRouter / LM Studio
- **Google Gemini**: Native `gemini-2.5-flash` / `gemini-2.5-pro`
- **Anthropic Claude**: Native Claude Vision API
- **Local Ollama**: Run `ollama pull qwen2.5vl:7b` for 100% offline, zero-cost AI translation, formula, table &amp; document recognition

### 2. Local Content-Aware Smart Eraser
Instead of uploading your private screenshots to a cloud inpainting server, `SmartEraserEngine` performs fast inward boundary propagation + Successive Over-Relaxation (SOR) harmonic diffusion locally in milliseconds to cleanly remove text, dates, UI icons, and watermarks.

### 3. One-Click Privacy Auto-Redaction
Before pasting a terminal, dashboard, or IDE screenshot into Slack, GitHub, or social media, hit **Privacy Redact** in the floating toolbar. Kacha scans the selection locally with Apple Vision + precision regex &amp; Luhn validation and drops mosaic/blur/solid bars precisely over every secret token, email, phone number, IPv4, ID card, or credit card.

---

## Shortcuts

| Action | Default Shortcut |
| :--- | :---: |
| Capture &amp; Annotate (press `C` before drag to copy color, `Tab` to cycle HEX/OKLCH/Tailwind) | `⌘ ⇧ A` |
| Pin Clipboard (supports both images &amp; plain text cards) | `⌘ ⇧ P` |
| Scrolling Long Screenshot | `⌘ ⇧ L` |
| Region Screen Recorder (GIF / WebP / APNG / MP4) | `⌘ ⇧ R` |
| Quick Offline OCR &amp; Barcode Scanner | `⌘ ⇧ O` |
| Hide / Show All Pinned Windows | `⌥ ⇧ H` |

---

## Architecture

```mermaid
flowchart TB
    subgraph App["KachaApp (Native AppKit + SwiftUI Menu Bar App)"]
        MB["AppDelegate & Carbon Global Hotkeys"]
        OV["CaptureOverlayWindow (ScreenCaptureKit + Magnifier + Vector Canvas)"]
        PIN["PinWindowController (Floating Pins + In-Place Translation + Visual Diff)"]
        LC["LongCaptureController (Click-Through Frame + Live Stitch Preview)"]
        REC["ScreenRecorderSession (SCStream H.264 + Keystroke HUD + Ripples + Webcam PiP + Middle-Cut Editor)"]
        AIUI["ProAIWorkspace · OCRStudio · BeautifyEditor · HistoryBrowser · Settings"]
    end

    subgraph Core["KachaCore (Pure Testable Engines — 0 External Dependencies)"]
        OCR["VisionOCREngine (Apple Vision OCR + Barcodes)"]
        PRIV["PrivacyRedactor (Regex + Luhn Sub-Box Projection)"]
        ERASE["SmartEraserEngine (Local Telea + SOR Harmonic Inpainting)"]
        STITCH["LongScreenshotStitcher (Multi-Scale NCC Overlap Matching)"]
        RENDER["ImageRenderer (Annotations · Beautify · In-Place Translation · Diff Heatmap)"]
        COLOR["ColorInspector (sRGB → OKLCH · Nearest Tailwind Token)"]
        AI["AIProviderClient & ProAIServices (OpenAI · Gemini · Claude · Ollama)"]
        SYNC["ExportService (PNG/JPEG/WebP/PDF/GIF) · HistoryStore · ConfigSyncEngine"]
    end

    App --> Core
```

---

## Build From Source

Requires **macOS 14.0+** and **Swift 5.10+ / Xcode**.

```bash
git clone https://github.com/reddaylight/kacha.git
cd kacha

# Run unit test suite
swift test

# Build & launch release Kacha.app (~4.2 MB)
./scripts/run-app.sh

# Package release DMG, ZIP & SHA256SUMS.txt
./scripts/package-release.sh 0.1.0
```

## License

Released under the [MIT License](LICENSE). Contributions, issues, and feature ideas are warmly welcome!
