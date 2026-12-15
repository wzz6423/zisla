# zisla 官网

[English](README.md) | **简体中文**

这是仓库的 TypeScript 官网，使用 Vite 构建。首页保留简洁的功能介绍、下载和完整功能导览；详细步骤与使用限制在帮助页查看。文案覆盖 17 种语言，下载入口与更新日志对应 v0.1.27（2026-12-12）。

## 用户帮助

从页头或页脚打开「帮助」进入 `help.html`。目录会随滚动标出当前指南，窄屏下可横向浏览。每组指南包含步骤、快捷键、权限和保存位置。三个视频片段在播放前显示封面，使用演示数据和英文字幕。

链接格式为 `help.html?lang=<siteLocale>#guide-<id>`。切换语言保留当前指南；旧首页的 `#help`、`#guide-*` 和 `#workflow-*` 链接转入帮助页。开发资料按所选语言打开完整文档。英文与简体中文保留原路径，其余 15 种语言集中在 `docs/locales/<siteLocale>/`。[语言索引](../docs/locales/README.md)列出六份文档。

首页粒子动画离开视口后暂停，返回时恢复。开启「减弱动态效果」后，粒子保持静止，菜单、常见问题和主题切换直接显示结果。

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
- Release v0.1.27：https://github.com/wzz6423/zisla/releases/tag/v0.1.27
- Apple 芯片 DMG：https://github.com/wzz6423/zisla/releases/download/v0.1.27/zisla-v0.1.27-macOS-arm64.dmg
- Apple 芯片 ZIP：https://github.com/wzz6423/zisla/releases/download/v0.1.27/zisla-v0.1.27-macOS-arm64.zip
- Universal DMG：https://github.com/wzz6423/zisla/releases/download/v0.1.27/zisla-v0.1.27-macOS-universal.dmg
- Universal ZIP：https://github.com/wzz6423/zisla/releases/download/v0.1.27/zisla-v0.1.27-macOS-universal.zip
- Intel DMG：https://github.com/wzz6423/zisla/releases/download/v0.1.27/zisla-v0.1.27-macOS-x86_64.dmg
- Intel ZIP：https://github.com/wzz6423/zisla/releases/download/v0.1.27/zisla-v0.1.27-macOS-x86_64.zip
