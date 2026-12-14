# GitHub 与自动化

现行要求以 [贡献指南](../CONTRIBUTING.zh-CN.md) 和 [PR 模板](../.github/PULL_REQUEST_TEMPLATE.md) 为准。

## gh-actions-workflow-registry-default-branch

GitHub Actions 的已注册 workflow 取自默认分支。只在特性分支新增的 workflow，不会由 `pull_request_target`、`issue_comment` 或 `workflow_dispatch` 触发；不要以为找不到 run 就一定是 YAML 配置错了。`pull_request` 与这些事件的定义来源不同。

合并前可提取步骤的 `run:` 原文，给 `GITHUB_OUTPUT` 临时文件，并替换网络命令为测试桩，分别断言路由、退出码和重试行为。Bash 函数若作为 `if` 条件执行，不能依赖 `set -e` 在函数体内终止失败；须显式返回。涉及写入 check run 的端到端验证使用有相应权限的 GitHub App，不从个人 PAT 的拒绝推断脚本逻辑有误。

## zisla-coauthor-trailer-convention

将 `Co-authored-by: Name <email>` 写进参与变更的分支 commit 尾部，与 PR 正文的 `AI Attribution` 一致。仅写正文不保证 squash 后保留署名。名称和邮箱遵循当前贡献规则，不照抄历史 PR；合并后按需检查最终 commit 的 trailer。

## zisla-skip-all-sticky-across-pushes

**已修复：** 旧版 gate 重放整个 PR 的评论线程，导致 skip 指令在推送新提交之后仍生效。`955f2ba2` 将指令限制到对应头提交；新提交使之前的指令过期，无需先评论 `unskip-all`。

**检查语义：** GitHub 可把 `skipped` 当作满足必需检查，但这不代表实际运行或通过。核对当前提交、实际运行结论，以及 [路径范围](../.github/ci-skip.json)，不要用跳过来掩盖失败。

## zisla-pr-body-contract-silent-label-skip

**历史失败：** 缺 `GitHub Project`、`PR Type` 或 `AI Attribution` 时，解析结果可能为空，旧版 PR Automation 仍显示成功但没有打标签；手动补的契约标签也可能被自动移除。

**验证：** 以当前模板的七个小节为准。用支持 `filter_map` 的 Ruby 运行 [`pr-metadata.rb`](../.github/scripts/pr-metadata.rb) 的 `validate` 命令，同时提供标题和正文文件；修改后核对 `PR Quality` 状态和实际标签，不仅看 workflow 总状态。

## github-license-detection-13-only

**2026-09 实测：** GitHub `/licenses` API 当时返回 13 项，不含 PolyForm。SPDX 收录不等于 GitHub 侧栏会识别；以 API 和实际仓库显示为准，不把历史数量当成平台保证。需要法律正文时，从 [SPDX 许可证原文库](https://github.com/spdx/license-list-data/tree/main/text) 或许可证官方发布方核对，不凭记忆起草。
