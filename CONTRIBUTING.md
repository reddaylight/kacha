# Contributing to Kacha

Thanks for considering contributing to **Kacha**!

## Development Setup

- **macOS 14.0+** (Apple Silicon recommended)
- **Xcode / Swift 5.10+**
- Optional: `brew install ffmpeg` (for 2-pass palette GIF encoding; native ImageIO fallback works without it)

```bash
# Run unit tests
swift test

# Build & launch release Kacha.app
./scripts/run-app.sh
```

## Architecture Guidelines

- Keep pure, testable engines, data models, AI protocol adapters, and image processing inside `Sources/KachaCore` with accompanying XCTest coverage in `Tests/KachaCoreTests`.
- Keep AppKit / SwiftUI windows, overlays, and macOS system integrations inside `Sources/KachaApp`.
- Keep **zero mandatory third-party dependencies** — prefer Apple system frameworks (`ScreenCaptureKit`, `Vision`, `CoreImage`, `AVFoundation`, `ImageIO`) so builds remain fast, lean, and auditable.

## Pull Requests

1. Fork the repository and create a descriptive feature branch (`feat/...` or `fix/...`).
2. Ensure `swift test` and `./scripts/build-app.sh release` both pass cleanly.
3. Open a Pull Request describing the user-facing impact and technical details.
