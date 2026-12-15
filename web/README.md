# zisla website

**English** | [简体中文](README.zh-CN.md)

This directory contains the repository's TypeScript website, built with Vite. The homepage keeps concise feature introductions, downloads and the full feature tour; detailed instructions and limits are in Help. Copy supports 17 languages; download links and the changelog match v0.1.27 (2026-12-12).

## User help

Open Help from the header or footer to visit `help.html`. The table of contents highlights the current guide as you scroll. On narrow screens, swipe across it to browse other guides. Each guide includes steps, shortcuts, permissions and save locations. Three video excerpts show a poster before playback and use demonstration data and English captions.

Links use `help.html?lang=<siteLocale>#guide-<id>`. Language switching retains the selected guide; old homepage `#help`, `#guide-*` and `#workflow-*` links forward to the help page. Developer links select complete documents in the chosen language. English and Simplified Chinese keep their original paths; the other 15 locales share `docs/locales/<siteLocale>/`. The [language index](../docs/locales/README.md) lists all six documents.

The homepage pauses the particle animation when it leaves the viewport and resumes it on return. With Reduce Motion enabled, the particles stay still and menus, FAQ answers and theme changes appear immediately.

## Run locally

```bash
cd web
npm install
npm run dev
```

Production build:

```bash
npm run build
```

Links currently used by the website:

- Source: https://github.com/wzz6423/zisla
- Release v0.1.27: https://github.com/wzz6423/zisla/releases/tag/v0.1.27
- Apple Silicon DMG: https://github.com/wzz6423/zisla/releases/download/v0.1.27/zisla-v0.1.27-macOS-arm64.dmg
- Apple Silicon ZIP: https://github.com/wzz6423/zisla/releases/download/v0.1.27/zisla-v0.1.27-macOS-arm64.zip
- Universal DMG: https://github.com/wzz6423/zisla/releases/download/v0.1.27/zisla-v0.1.27-macOS-universal.dmg
- Universal ZIP: https://github.com/wzz6423/zisla/releases/download/v0.1.27/zisla-v0.1.27-macOS-universal.zip
- Intel DMG: https://github.com/wzz6423/zisla/releases/download/v0.1.27/zisla-v0.1.27-macOS-x86_64.dmg
- Intel ZIP: https://github.com/wzz6423/zisla/releases/download/v0.1.27/zisla-v0.1.27-macOS-x86_64.zip
