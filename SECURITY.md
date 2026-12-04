# Security Policy

## Local-First Privacy Architecture

- **Offline by default**: Screenshots, annotations, pins, Apple Vision OCR, privacy auto-redaction, local Smart Eraser, long screenshots, screen recordings, and OCR history indexing run **100% locally on your Mac** with zero telemetry or analytics.
- **BYOK AI calls**: Images are only transmitted when you explicitly invoke an AI Pro action (Translate, Document, Table, Formula, or Copilot), and ONLY directly to the provider endpoint you configured (or `127.0.0.1` when using local Ollama).
- **Safe config sync**: By default, `ConfigSyncEngine` strips API keys and WebDAV passwords before exporting `kacha-config.json` to iCloud Drive, WebDAV, or Git-tracked folders.

## Reporting a Vulnerability

If you discover a security vulnerability, please do not open a public issue. Instead, report it privately via GitHub Security Advisories on [`reddaylight/kacha`](https://github.com/reddaylight/kacha/security/advisories/new).
