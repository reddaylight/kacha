<div align="center">
  <a href="https://github.com/reddaylight/kacha/releases">
    <img src="docs/images/social-preview.png" alt="Kacha — Cross-Platform Native Screenshot, Pin, OCR, AI Suite & Screen Recorder" width="100%" />
  </a>

  <br />
  <br />

  <h1>Kacha（咔嚓）</h1>
  <p><strong>Open-source, ultra-lightweight native screenshot, floating pin, offline OCR, BYOK/Ollama AI workspace &amp; screen recording studio for macOS (Apple Silicon &amp; Intel) and Windows.</strong></p>

  <p>
    <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a>
  </p>

  <p>
    <a href="https://github.com/reddaylight/kacha/releases"><img src="https://img.shields.io/github/v/release/reddaylight/kacha?style=flat-square&color=6366f1&label=Release" alt="Release" /></a>
    <a href="https://github.com/reddaylight/kacha/releases"><img src="https://img.shields.io/github/downloads/reddaylight/kacha/total?style=flat-square&color=10b981&label=Downloads" alt="Downloads" /></a>
    <a href="https://github.com/reddaylight/kacha/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/reddaylight/kacha/ci.yml?style=flat-square&label=CI" alt="CI" /></a>
    <img src="https://img.shields.io/badge/macOS-Apple%20Silicon%20%7C%20Intel-06b6d4?style=flat-square" alt="macOS Apple Silicon and Intel" />
    <img src="https://img.shields.io/badge/Windows-10%20%7C%2011%20(x64)-0ea5e9?style=flat-square" alt="Windows 10/11 x64" />
    <img src="https://img.shields.io/badge/license-MIT-34d399?style=flat-square" alt="MIT License" />
  </p>

  <p>
    <a href="#quick-install"><strong>Download</strong></a> ·
    <a href="#screenshots"><strong>Screenshots</strong></a> ·
    <a href="#feature-scenarios"><strong>Scenarios</strong></a> ·
    <a href="#ai-engine"><strong>BYOK / Ollama AI</strong></a> ·
    <a href="#shortcuts"><strong>Shortcuts</strong></a> ·
    <a href="#architecture"><strong>Architecture</strong></a>
  </p>
</div>

---

## Screenshots

### 1. CleanShot-Grade 90-9-1 Frosted Studio Floating Toolbar
Unified concentric obsidian-glass dock (`16px` outer / `10px` inner radii): precision vector annotation tools, content-aware Smart Eraser, collapsed single-dot color/stroke popover, quiet silver workflow pills (`Redact`, `Beautify`, `OCR`, `Translate`, `AI Suite`, `Scroll`, `Record`, `Pin`), and one crisp pure-white `✓ Copy` primary CTA.

<img src="docs/images/preview-toolbar.png" alt="Kacha 90-9-1 Frosted Studio Floating Toolbar" width="100%" />

### 2. Concentric Gallery Mockup &amp; Beautify Studio
Wrap raw screenshots in curated gradient or minimal backdrops, social aspect ratios, window chrome rims, cool air shadows, and custom watermarks inside a tactile porcelain studio.

<img src="docs/images/preview-beautify.png" alt="Kacha Beautify Mockup Studio" width="100%" />

### 3. Multimodal AI Workspace &amp; Ask-Screenshot Copilot
Translate screenshots in-place, reconstruct Markdown/Word documents, extract Excel/CSV tables and LaTeX formulas, or chat multi-turn with your screenshot via BYOK or 100% offline local Ollama.

<img src="docs/images/preview-ai.png" alt="Kacha Multimodal AI Workspace & Copilot" width="100%" />

### 4. Porcelain Preferences &amp; Live Tactile Keycap Recorder
Customize single-hand global shortcuts (`⌥ 1` – `⌥ 6` / `Alt + 1` – `Alt + 6`), BYOK/Ollama providers, Luhn-verified privacy redaction rules, and vendor-free cross-device sync.

<img src="docs/images/preview-settings.png" alt="Kacha Porcelain Preferences & Keycap Recorder" width="100%" />

---

## Feature Scenarios

**Kacha（咔嚓）** is crafted natively for **macOS (Apple Silicon & Intel)** and **Windows 10/11 (x64)** — zero Electron bloat, zero subscription paywalls, and local-first privacy across every daily workflow:

### 1. Precision Capture, Vector Annotation & Smart Erase
- **Smart Window Snapping & HiDPI Vector Canvas**: Hover to auto-snap any application window or drag to select; nudge selection by 1px with arrow keys; annotate inline with rounded rectangles, ellipses, tapered arrows, lines, smooth freehand pen, translucent highlighter, auto-incrementing step badges (`1`, `2`, `3`), inline text, mosaic, and Gaussian blur with full Undo/Redo.
- **Local Content-Aware Smart Eraser**: Brush over stray text, timestamps, UI artifacts, or watermarks and seamlessly reconstruct the underlying background locally via Telea boundary propagation + SOR harmonic diffusion — no cloud upload required.
- **Lossless Export**: Copy to clipboard, auto-save to folder, or export as **PNG, JPEG, WebP, or high-DPI PDF**.

### 2. Multi-Tasking Reference & Floating Pin Windows
- **Pin Anything Always-on-Top**: Pin screenshots, clipboard images, or even clipboard plain text as crisp floating cards across all desktops/Spaces.
- **Fluid Pin Controls**: Scroll wheel to zoom, `⌥`/`Alt` + scroll to adjust opacity, double-click to collapse to a compact thumbnail, rotate 90°, mirror flip, grayscale comparison mode, and **Click-Through Mode** for tracing or overlaying designs.
- **Visual Pin Diff Mode**: Compare any two pinned screenshots side-by-side with a **Split Curtain Slider**, **Pixel Diff Heatmap**, or **Onion Skin** overlay — ideal for UI/CSS reviews and regression checks.

### 3. Cross-Language Reading, Research & Structured Extraction
- **Built-in Offline OCR & Barcodes**: Uses **Apple Vision** on macOS and **Windows.Media.Ocr (WinRT)** on Windows for instant, 100% offline text extraction (`zh / en / ja / ko`), plus QR code & industrial barcode recognition.
- **Screenshot AI Translation with In-Place Replacement**: Automatically samples each text block's background color and overlays translated text directly onto the screenshot or pinned window, with one-click toggle between original and translated views.
- **Document, Table & Math Formula Recognition**:
  - Convert papers, slides, and web articles into clean **Markdown** or **Word (`.doc`)**.
  - Extract tables with an interactive preview grid, one-click **Excel/Numbers TSV** copy, **CSV** export, and **Markdown table** output.
  - Recognize complex mathematical formulas into clean **LaTeX**.
- **Ask Screenshot AI Copilot**: Highlight any error log, code block, chart, or UI screen and run a multi-turn Q&A directly on the capture.

### 4. Privacy-First Sharing & Instant Visual Beautification
- **One-Click Privacy Auto-Redaction**: Before sharing terminal logs, dashboards, or chat screens, click **Privacy Redact** to locally detect and cover API keys (`sk-`, `AIza`, `ghp_`, `AKIA`), JWTs, emails, phone numbers, IPv4 addresses, ID numbers, Luhn-verified bank cards, and custom regexes with mosaic, blur, or solid bars.
- **Instant Screenshot Beautifier**: Wrap raw captures in 7 curated gradient/minimal backdrops, social/blog aspect ratios (`16:9`, `4:3`, `1:1`, `3:2`), optional dark/light window titlebars or glass rims, soft ambient shadows, and custom watermarks.

### 5. Long Pages, Tutorials & Motion Capture
- **Real-Time Scrolling Long Screenshot**: Click-through capture frame lets you scroll long webpages, chat threads, or spreadsheets naturally while Kacha stitches frames live (vertical or horizontal) and automatically skips sticky headers.
- **Tutorial-Grade Screen Recording**: Record any region with real-time **Keystroke HUD**, **Mouse Click Ripples** (left/right differentiated), and draggable circular **Webcam PiP** (macOS).
- **Dual-Handle & Middle-Cut Timeline Editor**: Trim start/end, splice out middle mistakes or pauses, adjust playback speed (`0.5x–3x`), and export as crisp **GIF, animated WebP, APNG, or H.264 MP4**.

### 6. Developer Color Inspector, OCR History & Cross-Device Sync
- **Developer Pixel Loupe**: Magnify pixels around the cursor and copy color values in `HEX`, `RGB`, `HSL`, CSS Color 4 **`OKLCH`**, nearest **`Tailwind CSS`** color token, or `SwiftUI Color` (`Tab` to cycle format, `C` to copy).
- **OCR-Indexed History Library**: Every capture is indexed locally in the background so you can find old screenshots instantly by typing any word inside them.
- **Open Cross-Platform Config Sync**: Sync settings, AI presets, and privacy rules between macOS & Windows via **Local/Git/OneDrive Folder**, **iCloud Drive**, or **WebDAV** — API keys are stripped by default for safety.

---

## Quick Install

### 🍎 macOS (Apple Silicon M1–M4 & Intel x64 · macOS 14+)

**Option 1: One-Line Auto-Installer (Recommended — auto-detects Apple Silicon vs Intel & clears unsigned app warning)**
```bash
curl -fsSL https://raw.githubusercontent.com/reddaylight/kacha/main/scripts/install-mac.sh | bash
```

**Option 2: Manual `.dmg` / `.zip` Download**
Download from **[GitHub Releases](https://github.com/reddaylight/kacha/releases)**:

| Package | Target Chip | Notes |
| :--- | :--- | :--- |
| **`Kacha-x.y.z-arm64.dmg`** | Apple Silicon (M1/M2/M3/M4) | Lean native `arm64` build (~2.5 MB DMG) |
| **`Kacha-x.y.z-x64.dmg`** | Intel Mac (`x86_64`) | Native `x86_64` build |
| **`Kacha-x.y.z-universal.dmg`** | Universal (Apple Silicon + Intel) | Works on all Macs |

> If macOS shows *"unverified developer"* or *"app is damaged"* (standard for unnotarized open-source apps), run once in Terminal:
> `xattr -cr /Applications/Kacha.app`
> On first capture (`⌥ 1`), grant **Screen Recording** access in *System Settings → Privacy & Security → Screen Recording*.

### 🪟 Windows 10 / 11 (64-bit x64)

Download from **[GitHub Releases](https://github.com/reddaylight/kacha/releases)**:

| Package | Recommendation | Notes |
| :--- | :--- | :--- |
| **`Kacha-x.y.z-win-x64-setup.exe`** | **Recommended** | Standard installer with Start Menu shortcut, optional autostart & clean uninstall |
| `Kacha-x.y.z-win-x64-portable.exe` | Portable | Single-file zero-install executable |
| `Kacha-x.y.z-win-x64.zip` | Archive | Unzip and launch `Kacha.exe` |

> If Windows SmartScreen displays *"Windows protected your PC"* on first run, click **More info → Run anyway**. Every release ships with `SHA256SUMS.txt`.

---

## AI Engine

Kacha never charges a subscription or proxies your images through third-party servers. Open **Preferences → AI Engine** to connect any vision model directly:
- **OpenAI Compatible**: GPT-4o, DeepSeek, Qwen-VL (DashScope), SiliconFlow, OpenRouter, LM Studio
- **Google Gemini**: Native Gemini multimodal API
- **Anthropic Claude**: Native Claude Vision API
- **Local Ollama**: Run `ollama pull qwen2.5vl:7b` for 100% offline, zero-cost AI translation, table, formula, document, and copilot workflows

---

## Shortcuts

All shortcuts can be customized live in **Preferences → General & Shortcuts** using the interactive keycap recorder:

| Action | macOS | Windows |
| :--- | :---: | :---: |
| Capture & Annotate (`C` copies color, `Tab` cycles color format) | `⌥ 1` | `Alt + 1` |
| Pin Clipboard (Image or Plain Text Card) | `⌥ 2` | `Alt + 2` |
| Scrolling Long Screenshot | `⌥ 3` | `Alt + 3` |
| Region Screen Recorder (GIF / WebP / MP4) | `⌥ 4` | `Alt + 4` |
| Quick Offline OCR | `⌥ 5` | `Alt + 5` |
| Show / Hide All Pinned Windows | `⌥ 6` | `Alt + 6` |

---

## Architecture

Kacha uses a **Dual-Native Architecture** sharing the same feature set, algorithms, and cross-device `kacha-config.json` schema:

```mermaid
flowchart TB
    subgraph Mac["macOS Native (Swift · arm64 + x86_64 Universal)"]
        MCore["KachaCore: VisionOCR · PrivacyRedactor · SmartEraser · Stitcher · Renderer · ColorInspector · BYOK AI"]
        MApp["KachaApp: AppKit/SwiftUI · ScreenCaptureKit · Carbon Hotkeys · SCStream Recorder · Keystroke HUD · Webcam PiP"]
        MApp --> MCore
    end

    subgraph Win["Windows Native (.NET 8 · x64)"]
        WCore["Kacha.Core: WinRT Windows.Media.Ocr · PrivacyRedactor · SmartEraser · Stitcher · Renderer · ColorInspector · BYOK AI"]
        WApp["Kacha.App: WinForms/GDI+ · DWM Window Snap · Win32 Hotkeys · Low-Level Keystroke/Click Hook · GIF/MP4 Studio"]
        WApp --> WCore
    end

    Sync["Shared kacha-config.json Sync (Git / Folder / iCloud / WebDAV)"]
    MCore <--> Sync
    WCore <--> Sync
```

---

## Build From Source

### macOS (Apple Silicon / Intel / Universal)
```bash
swift test
./scripts/build-app.sh release universal   # or arm64 / x86_64
./scripts/package-release.sh 0.4.0 all
```

### Windows (x64)
```powershell
dotnet test windows/Kacha.Core.Tests/Kacha.Core.Tests.csproj -c Release
dotnet publish windows/Kacha.App/Kacha.App.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -o windows/publish-win-x64
```

## License

Released under the [MIT License](LICENSE). Contributions, issues, and feature ideas are welcome!
