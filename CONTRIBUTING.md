# Contributing to Kacha

Thanks for considering contributing to **Kacha**!

## Development Setup

### macOS (Apple Silicon & Intel)
- **macOS 14.0+**, **Xcode / Swift 5.10+**
- Optional: `brew install ffmpeg` (for 2-pass palette GIF encoding; native ImageIO fallback works without it)

```bash
swift test
./scripts/build-app.sh release universal
```

### Windows (10 / 11 x64)
- **Windows 10/11**, **.NET 8 SDK**
- Optional: Inno Setup 6 (`iscc`) for installer packaging, `ffmpeg` on `PATH` for H.264 MP4 export

```powershell
dotnet test windows/Kacha.Core.Tests/Kacha.Core.Tests.csproj -c Release
dotnet publish windows/Kacha.App/Kacha.App.csproj -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -o windows/publish-win-x64
```

## Architecture Guidelines

- Keep pure, testable engines, data models, AI protocol adapters, and image processing inside `Sources/KachaCore` (macOS) and `windows/Kacha.Core` (Windows), backed by unit tests.
- Keep `kacha-config.json` compatible across macOS and Windows for seamless multi-device sync.
- Keep **zero mandatory third-party runtime dependencies** — prefer native OS frameworks (`ScreenCaptureKit`/`Vision` on macOS, `Win32`/`WinRT` on Windows).
