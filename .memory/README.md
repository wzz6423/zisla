# Zisla 项目记忆库

集中记录可复用的根因、验证方法、工程限制、已确认修复和现行功能入口。遇到相似问题时先检索对应条目；标为历史或带日期的状态使用前先核对当前源码、外部服务和版本。

## 开发期间维护

Zisla 每次功能开发、bug 修复、重构、配置、测试或代码评审，都要在同一补丁中检查并更新相关记忆文件。修复同步到 `recent-regressions.md` 和根因主题；功能同步到 `features.md` 和对应主题；测试、构建、发布、自动化、国际化等经验写入相应分类。合并已有知识、修正过时状态，避免重复或空白条目。

只记录已验证且可复用的项目事实，附上能支持结论的验证和仓库内源码/测试/PR 链接；区分历史观测与当前状态。不要保存过程日志、个人路径、凭据、用户数据、临时文件或测试产物。对新增分类，维护本页导航、slug 清单和计数。

## 导航

- [功能索引](features.md)：按功能区定位正式文档与相关技术记忆。
- [近期已修复的回归](recent-regressions.md)：20 组回归，包含额度开关、登录状态与 GPT/Codex 代理修复。
- [macOS 运行时与交互](macos-runtime.md)：11 条系统边界、窗口、通知、辅助功能和 Mail 记录。
- [测试与故障诊断](testing-and-debugging.md)：12 条测试、统计、布局、编译、JSONL、番茄钟和打字统计诊断记录。
- [发布与更新](release-and-distribution.md)：10 条 release、Sparkle、Homebrew 和 TCC 记录。
- [GitHub 与自动化](github-and-automation.md)：5 条 workflow、PR、CI 和许可证记录。
- [官网与 i18n](web-and-i18n.md)：4 条官网验证与本地化记录。
- [Agent、Git 与 worktree](agents-git-and-worktrees.md)：9 条代理、字段口径、Git 和 worktree 记录。

## 计数与来源

归档完整保留了用户可见记忆索引中的 **44 个原始 slug**，并新增 7 个主题 slug，共 **51 个**。此外，功能表只是导航，不另计记忆；`recent-regressions.md` 记录 20 组回归。

原始记忆索引和全部 44 条原文可读；在保留可复用技术结论的同时，未复制私有机器路径、签名密钥内容、账户凭据、令牌查询方式、用户数据库样本、session ID 或临时探针数据。来源于机器、账户或服务的结果标为历史观测。现行代码可从链接直接核对。

## slug 索引

### macOS 运行时与交互

- `macos-system-alarm-and-dnd-blocked`
- `zisla-activespace-wrong-notification-center`
- `zisla-headphone-connection-notice-deduplication`
- `zisla-nonactivating-panel-focus-glass`
- `zisla-authorization-prompt-host-activates-app`
- `zisla-cursor-hide-exonerated-paths`
- `zisla-debug-app-ax-trust-needs-open`
- `zisla-cursor-visibility-oracle`
- `zisla-debug-service-single-slot`
- `zisla-mail-applescript-probe-constraints`

### 测试与故障诊断

- `zisla-mac-swift-test-full-graph`
- `zisla-jsonl-truncation-retry`
- `zisla-swiftui-layout-probe`
- `zisla-token-daily-undercount-root-cause`
- `zisla-background-sound-test-flaky`
- `zisla-visual-effect-candidate-grid`
- `zisla-pixel-assertion-metric-choice`
- `zisla-settingsview-release-silgen-crash`
- `zisla-shelf-layout-and-bookmark-fallback`

### 发布与更新

- `zisla-sparkle-feeds-all-404`
- `zisla-release-tag-naming`
- `gitee-release-tag-ops`
- `zisla-sparkle-local-e2e-update-test`
- `zisla-sparkle-live-feed-e2e-test`
- `zisla-sparkle-update-clears-quarantine`
- `zisla-sparkle-ed25519-key-locations`
- `zisla-homebrew-tap-cask-withdrawn`
- `zisla-duplicate-sparkle-updater`
- `macos-tcc-selfsigned-cert-survives-update`

### GitHub 与自动化

- `gh-actions-workflow-registry-default-branch`
- `zisla-coauthor-trailer-convention`
- `zisla-skip-all-sticky-across-pushes`
- `zisla-pr-body-contract-silent-label-skip`
- `github-license-detection-13-only`

### 官网与 i18n

- `zisla-web-i18n-verification-toolchain`
- `zisla-web-i18n-bundle-size`
- `zisla-i18n-tests-can-load-lproj`
- `zisla-i18n-gap-detection-method`

### Agent、Git 与 worktree

- `local-proxy-curl-ok-git-500`
- `zisla-concurrent-background-agents`
- `zisla-codex-cached-input-tokens-subset`
- `codex-cli-broken-npm-native-binary`
- `macos-case-rename-blocks-checkout`
- `zisla-worktree-cleanup-checklist`
- `zisla-worktree-bash-must-use-script-files`
- `git-rewrite-middle-commit-message-no-interactive`
- `zisla-push-needs-https-proxy`

## 新增 slug 索引

- `zisla-pomodoro-batched-countdown-updates`
- `zisla-lyrics-unknown-duration`
- `zisla-typing-stats-retry-backoff`
- `zisla-ai-quota-login-proxy-grok-build`
- `zisla-quick-note-scrollbar-gutter`
