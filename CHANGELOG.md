# Changelog

All notable changes to **Kacha** will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.2.0] - 2026-12-04

### Added
- **Full Windows 10/11 (x64) Native Client (`windows/`)**: Built with `.NET 8` + Win32 + WinRT (`Windows.Media.Ocr`), providing feature parity with macOS — system tray & global hotkeys, DWM smart window snapping, pixel magnifier & OKLCH/Tailwind color picker, vector annotations & local Smart Eraser, floating Pin windows with click-through & in-place AI translation, Visual Pin Diff, real-time long scrolling capture, Keystroke HUD & mouse click ripple recording with dual-handle/middle-cut GIF/MP4 trimmer, offline OCR, BYOK/Ollama AI Workspace, instant Beautifier, OCR-indexed History, and cross-platform config sync.
- **Windows Release Packaging & CI**: Added xUnit test suite (`Kacha.Core.Tests`), Inno Setup installer (`Kacha-x.y.z-win-x64-setup.exe`), single-file portable binary (`Kacha-x.y.z-win-x64-portable.exe`), and ZIP archive automated in GitHub Actions.
- **macOS Multi-Chip Support (Apple Silicon `arm64`, Intel `x64`, and `Universal`)**: Upgraded build, packaging, release, and one-line installer scripts to build and distribute dedicated `arm64`, `x64`, and `universal` `.dmg` / `.zip` packages.

### Changed
- Reorganized all documentation, repository metadata, and visual assets around Kacha's own core features and user workflows.

## [0.1.0] - 2026-12-04

### Added
- Initial native macOS release (`KachaCore` + `KachaApp`) with smart capture, vector annotations, floating pin windows, offline Apple Vision OCR & barcode detection, local harmonic Smart Eraser, privacy auto-redaction, instant beautifier, visual pin diff, real-time long scrolling capture, hardware screen recording with keystroke HUD / mouse ripples / webcam PiP / middle-cut trimmer, BYOK/Ollama AI workspace, OCR-indexed history, and open config sync.
