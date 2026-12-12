# zisla 官网

[English](README.md) | **简体中文**

官网使用 TypeScript 和 Vite 构建，支持 17 种语言。首页用示例数据演示 5 种灵动岛场景，可切换扁平与拟物风格，并跟随系统的「减少动态效果」设置。按分类可筛选 12 个模块和 21 项独立功能。下载入口与更新日志对应 v0.1.26（2026-11-29）。

## 用户帮助

页头与页脚的「帮助」打开独立的 `help.html`。可按功能名称、快捷键或权限搜索 15 组指南，导航链接会随搜索结果同步更新。每组指南都列出操作步骤、快捷键、权限和保存位置。三个视频片段复用原导览，使用演示数据和英文字幕。

链接格式为 `help.html?lang=<siteLocale>#guide-<id>`。切换语言保留当前指南；旧首页的 `#help`、`#guide-*` 和 `#workflow-*` 链接转入帮助页。开发资料按所选语言打开完整文档。英文与简体中文保留原路径，其余 15 种语言集中在 `docs/locales/<siteLocale>/`。[语言索引](../docs/locales/README.md)列出六份文档。

## 本地运行

```bash
cd web
npm install
npm run dev
```

生产构建：

```bash
npm run build
```

当前官网使用的链接：

- 源码：https://github.com/wzz6423/zisla
- Release v0.1.26：https://github.com/wzz6423/zisla/releases/tag/v0.1.26
- Apple 芯片 DMG：https://github.com/wzz6423/zisla/releases/download/v0.1.26/zisla-v0.1.26-macOS-arm64.dmg
- Apple 芯片 ZIP：https://github.com/wzz6423/zisla/releases/download/v0.1.26/zisla-v0.1.26-macOS-arm64.zip
- Universal DMG：https://github.com/wzz6423/zisla/releases/download/v0.1.26/zisla-v0.1.26-macOS-universal.dmg
- Universal ZIP：https://github.com/wzz6423/zisla/releases/download/v0.1.26/zisla-v0.1.26-macOS-universal.zip
- Intel DMG：https://github.com/wzz6423/zisla/releases/download/v0.1.26/zisla-v0.1.26-macOS-x86_64.dmg
- Intel ZIP：https://github.com/wzz6423/zisla/releases/download/v0.1.26/zisla-v0.1.26-macOS-x86_64.zip
