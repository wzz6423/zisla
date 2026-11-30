# 贡献指南

[English](CONTRIBUTING.md) | **简体中文** | [其他语言](docs/locales/README.md)

感谢你为 zisla 做出贡献。

## 问题反馈

感谢你提交 Issue。开始前请搜索已有的 Issue 和 Discussions，避免重复提交。

- 缺陷报告标题使用 `[Bug] 简短问题描述`，例如 `[Bug] 语音输入结束后未写入当前文本框`。正文至少包含 zisla 版本、macOS 与设备、安装方式、复现步骤、预期行为和实际行为。
- 功能建议标题使用 `[Feature] 简短需求描述`，例如 `[Feature] 支持自定义语音整理提示词`。正文说明当前问题、建议方案和已考虑的替代方案。
- 表单中的**所属范围**为必填，它决定 `area:*` 标签：`功能开发`、`缺陷修复`、`CI 与构建`、`文档`、`社区与讨论`。英文表单提供同一组选项，并映射到同一批标签。
- 日志、截图和录屏需先移除令牌、账号、本地路径等敏感信息。
- 安全漏洞请通过 [安全通告](https://github.com/wzz6423/zisla/security/advisories/new) 私下报告，不要公开提交 Issue。
- 自动化会打上 `bug` 或 `enhancement` 以及对应的 `area:*` 标签，并保留其他所有标签。标题前缀或必填字段不符合表单时会追加 `needs-more-info`，并用同一条评论列出缺失项；编辑 Issue 后该评论会自动更新。

## 开发

macOS 应用的代码位于 `mac/`，应用支持 macOS 14 及更高版本。 在配备 Apple 芯片的 Mac 上使用完整的 Xcode 27.2（Swift 6.4.2 和 macOS 27.2 SDK）与 Metal Toolchain，使本地构建和测试环境与 CI 一致。 Swift CodeQL 使用 macOS 26、Xcode 26.6 和 Swift 6.3.3 追踪构建。 实际调用 Vision OCR 的测试和 AI 进度布局测试使用同一套 macOS 26 配置。

```bash
cd mac
swift test
```

提交前请删除测试、构建和打包产生的二进制产物。

每次提交或 amend 前，在仓库根目录使用与 CI 一致的 SwiftFormat 0.64.7 执行 `make format`。检查差异，只保留当前任务需要的格式化。

## 分支和提交

- 从最新的 `main` 创建分支，前缀与该 PR 声明的类型一致：`feat/`（或 `feature/`）、`fix/`、`docs/`、`style/`、`refactor/`、`perf/`、`test/`、`chore/`、`build/`、`ci/`、`revert/`，例如 `fix/download-timeout` 或 `ci/skip-directive-timing`。
- 提交信息使用英文 [Conventional Commits](https://www.conventionalcommits.org/) 格式：`type(scope): description`，例如 `fix(ui): resolve layout issue in notch area`。
- 一个分支和一个 PR 应只处理一个明确目标；请避免混入格式化或无关重构。
- 发布分支 `publish-v*` 仅用于发布维护。除发布修复外，贡献请提交到 `main`。

## 拉取请求

感谢你提交 Pull Request。请在等待评审时确认以下要求。

- **PR 标题**必须使用英文 Conventional Commit 格式，例如：
  - `feat(ci): add PR quality gates`
  - `fix(mac): resolve memory leak in overlay`
  - `docs: update contributing guidelines`
  允许的类型：`feat`、`fix`、`docs`、`style`、`refactor`、`perf`、`test`、`chore`、`build`、`ci`、`revert`。

- **PR 正文**必须使用英文，并包含 `.github/PULL_REQUEST_TEMPLATE.md` 提供的 `Summary`、`GitHub Project`、`PR Type`、`Validation`、`Risk and Rollback`、`Related Issue`、`AI Attribution` 七节。
  - `GitHub Project` 保留模板给出的 `- Project: zisla Development`。`Project Automation` 据此把 PR 放进共享看板。
  - `GitHub Project` 中必须填写 `Start date` 和 `Target date`，各出现一次，使用 `YYYY-MM-DD` 格式的真实日期；`Target date` 不能早于 `Start date`。缺失、留空、仅写在注释中、重复或无效的日期都会导致 `PR Quality` 失败。`Submitted date` 自动取 UTC+08:00 的创建日期；`End date` 在 PR 合并时自动填写，两者都不需要手动输入。
  - `PR Type` 只写一条 `- Type:`，且必须能解析为标题中的类型。标题使用规范类型；正文同时接受类型标签名和已配置别名，因此 `fix`、`bug`、`bug fix`、`bugfix`、`hotfix` 都会解析为 `fix`。`PR Automation` 会根据解析后的类型打标签，例如 `fix` 对应 `bug`。
  - `Project Automation` 按配置的标签映射（包含 PR 类型标签）选择 `Status`，关闭或合并后设为 `Done`，不需要手动填写。
  - `Summary` 必须说明改动；`Risk and Rollback` 必须各填写一条非空的 `Risk` 和 `Rollback`。
  - 每项 `Validation` 都从自己的 `- Status:` 开始，精确声明 `passed`、`failed` 或 `not run`。每项 `passed` 或 `failed` 都需要自己的非空 `Command` 和 `Result`；每项 `not run` 都需要自己的非空 `Reason`，不能借用其他项的字段。测试失败时如实填写 `failed`。
  - `Related Issue` 要么用 `Closes #123` 之类的关键字关联 Issue（同时自动打上 `development`），要么写成 `None`。
  - `AI Attribution` 必须声明且仅声明一条非空的 `- Agent:`。声明了具体 agent 时，必须补一条 `- Co-authored-by: Name <email>`，并且该 trailer 必须真实出现在至少一个 commit 上，同时会自动打上 `ai-assisted`。

  标题示例：`fix(ci): validate every PR metadata entry`

  正文示例（请填写实际验证结果）：

  ```markdown
  ## Summary
  - Validate every PR metadata field and each Validation entry independently.
  - Keep contributor welcome replies aligned with the current PR template.

  ## GitHub Project
  - Project: zisla Development
  - Start date: 2026-10-05
  - Target date: 2026-10-12
  <!--
  Automatic Project fields (illustration only; not PR body inputs):
  - Submitted date: 2026-10-05 (PR creation date in UTC+08:00)
  - End date: 2026-10-12 (assumed merge date in UTC+08:00; blank before merge)
  Automation updates Project date fields and the PR Timeline; it does not fill these comment lines.
  -->

  ## PR Type
  - Type: fix

  ## Validation
  - Status: passed
  - Command: ruby .github/scripts/pr-metadata-test.rb
  - Result: All PR metadata contract tests passed.

  - Status: passed
  - Command: ruby .github/scripts/contributor-welcome-test.rb
  - Result: Both documented examples pass PR validation and the welcome reply preserves the complete example.

  - Status: passed
  - Command: actionlint .github/workflows/*.yml
  - Result: All workflow files passed actionlint.

  - Status: not run
  - Reason: Local macOS tests were not run because this change only affects PR metadata and contributor guidance. Platform checks still run in CI.

  ## Risk and Rollback
  - Risk: Stricter metadata checks may reject incomplete PR descriptions; no application behavior changes.
  - Rollback: Revert this pull request to restore the previous metadata checks and guidance.

  ## Related Issue
  None

  ## AI Attribution
  - Agent: Codex
  - Co-authored-by: Codex <noreply@openai.com>
  ```

  日期示例：假设 PR 于 2026-10-05 创建、2026-10-12 合并（UTC+08:00）。代码注释中的自动字段只展示 Project 的示例值，不是输入项；自动化更新 GitHub Project 和 PR Timeline，不会填写这些示例注释行。

  | 日期 | 创建时（2026-10-05） | 合并后（2026-10-12） | 来源 |
  | --- | --- | --- | --- |
  | `Start date` | 2026-10-05 | 2026-10-05 | 必须手填 |
  | `Target date` | 2026-10-12 | 2026-10-12 | 必须手填 |
  | `Submitted date` | 2026-10-05 | 2026-10-05 | 自动取创建日期 |
  | `End date` | 空 | 2026-10-12 | 自动取合并日期 |

- `PR Quality` 检查会自动验证上述格式；状态检查未通过时不能合并。随后 `PR Automation` 负责打标签与指派。
- macOS 代码变更必须运行 `cd mac && swift test`；涉及界面时请用文字说明实际验证结果。
- PR 正文和发版说明均可只使用文字，不需要图片、截图或封面。
- 修改功能、行为、默认值、构建方式或发布流程时，同一补丁同步正式文档与官网帮助。官网用户文案覆盖 17 种语言，复用现有帮助结构和集中本地化文档目录。
- 不要提交 `.build`、`dist`、下载文件、日志、令牌、签名材料或其他个人数据。
- `main` 和 `publish-v*` 受保护，只能通过检查并完成评审的 PR 合并。

## 跳过 CI

当改动确实不可能影响某些检查时（例如纯文档修改），维护者与被请求的 reviewer 可以跳过它们。在 PR 评论中单独一行写下指令：

| 指令 | 效果 |
| --- | --- |
| `skip-all` | 跳过 `.github/ci-skip.json` 中列出的所有工作流。 |
| `skip-<workflow>` | 按名称、文件名或别名跳过单个工作流，例如 `skip-swift`、`skip-web-ci`、`skip-Web CI`。 |
| `unskip-all` | 取消所有跳过指令。 |
| `unskip-<workflow>` | 恢复单个工作流。 |

- 指令后面可以接自由文本，例如 `skip-all: documentation only change`。
- 工作流可以直接写 GitHub 上显示的名字（含空格），因此 `skip-CI Lint` 与 `skip-lint` 等价；匹配时取最长的已知名称，剩下的词作为备注。
- 只有仓库 owner、组织成员、协作者或被请求的 reviewer 的指令才生效，机器人评论一律忽略。
- `CI Skip` 会取消正在运行的任务，把被跳过的检查标记为成功以满足必需检查，打上 `skip-ci` 标签，并复用同一条评论汇总当前决策。
- 每次评论都会重放整个评论区，因此最新的指令始终生效。
- 一旦推送了新 commit，此前的指令随即失效：指令只能针对作者当时看到的代码，否则被标记为成功的检查会让未经构建的新 commit 直接合并。每次推送都会重新运行 `CI Skip`，摘掉 `skip-ci` 标签并恢复检查，摘要评论里会列出失效的指令。若新 commit 同样需要跳过，请再评论一次。
- 维护者也可以不用新增评论，在 **Actions -> CI Skip -> Run workflow** 里填入 PR 编号重新应用当前决策。
- `.github/ci-skip.json` 记录了每个工作流发布的检查名；清单与工作流不一致时 `CI Checks` 会失败。

## 按路径裁剪检查

平台相关的工作流只在 PR 改动了它构建的文件时才运行，所以文档改动按所属路径决定是否运行平台检查：

| 工作流 | 触发它的改动路径 |
| --- | --- |
| `Swift Tests` | `mac/**`、`Makefile`、`.swiftformat`、`.github/**` |
| `Web CI` | `web/**`、`promo/**`、`docs/**`、`.github/**` |

- 范围由 `.github/ci-skip.json` 的 `paths` 字段决定；没有声明 `paths` 的工作流始终运行，因此 `CI Lint`、`PR Quality Gates`、`CodeQL`、`Dependency Review` 每个 PR 都会跑。仓库卫生与技能验证属于 `CI Checks`；旧 `hygiene` 和 `skills` 别名不再使用。
- 只要改动了 `.github/` 下的文件就全部运行，因为改 CI 必须在所有平台上验证。
- 裁剪用的是 job 级条件而不是工作流的 `paths:` 过滤器，这样必需检查会报告成功，而不是一直挂在 pending。
- 文件重命名会同时按旧路径和新路径匹配，且比较时忽略大小写。
