# zisla website

**English** | [简体中文](README.zh-CN.md)

This TypeScript site uses Vite and supports 17 languages. The homepage previews five Dynamic Island scenes with sample data in flat and skeuomorphic styles. Use the category filters to explore 12 modules and 21 related features. The preview respects reduced motion. Downloads and the changelog match v0.1.26 (2026-11-29).

## User help

The Help links in the header and footer open `help.html`. Search 15 guides by feature, shortcut or permission. The results and the navigation links update together. Each guide includes steps, shortcuts, permissions and save locations. Three video excerpts reuse the existing tour with demonstration data and English captions.

Links use `help.html?lang=<siteLocale>#guide-<id>`. Language switching retains the selected guide; old homepage `#help`, `#guide-*` and `#workflow-*` links forward to the help page. Developer links select complete documents in the chosen language. English and Simplified Chinese keep their original paths; the other 15 locales share `docs/locales/<siteLocale>/`. The [language index](../docs/locales/README.md) lists all six documents.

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
- Release v0.1.26: https://github.com/wzz6423/zisla/releases/tag/v0.1.26
- Apple Silicon DMG: https://github.com/wzz6423/zisla/releases/download/v0.1.26/zisla-v0.1.26-macOS-arm64.dmg
- Apple Silicon ZIP: https://github.com/wzz6423/zisla/releases/download/v0.1.26/zisla-v0.1.26-macOS-arm64.zip
- Universal DMG: https://github.com/wzz6423/zisla/releases/download/v0.1.26/zisla-v0.1.26-macOS-universal.dmg
- Universal ZIP: https://github.com/wzz6423/zisla/releases/download/v0.1.26/zisla-v0.1.26-macOS-universal.zip
- Intel DMG: https://github.com/wzz6423/zisla/releases/download/v0.1.26/zisla-v0.1.26-macOS-x86_64.dmg
- Intel ZIP: https://github.com/wzz6423/zisla/releases/download/v0.1.26/zisla-v0.1.26-macOS-x86_64.zip
