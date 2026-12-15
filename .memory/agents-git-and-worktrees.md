# Agent、Git 与 worktree

## local-proxy-curl-ok-git-500

**历史故障：** 代理能访问 GitHub HTTP API，不代表 Git smart HTTP 也能访问。一次 `git ls-remote` 返回 500，脚本将空 SHA 拼入图标 URL，导致后续请求全是 404。另一次则是 API 超时、SSH 正常。按当下的错误选择传输方式，不把某一路径当成固定首选。

**防回归：** 固定依赖 revision 时核对命令退出码和返回值；SHA 为空或无效就停止，不要生成带空路径段的下游 URL。

## zisla-concurrent-background-agents

**常见症状：** 多个会话共享 checkout 时，Swift 会编译到其他任务未写完的文件，报 `input file ... was modified during the build` 或无关文件的编译错误。基于旧快照写回整个文件也可能覆盖刚加入的修改，甚至编译仍绿。

**处理：** 优先为写任务使用独立 worktree 与 `--scratch-path`。共享目录中先核对 `git status`、构建对应的源码版本和失败行；发现文件变化就重读并检查关键改动仍在。若其他改动已在正确层修好同一问题，转做回归验证，不重复叠补丁。

## zisla-codex-cached-input-tokens-subset

**字段口径：** 历史 `token_count` 样本逐事件满足 `input_tokens + output_tokens == total_tokens`。Codex 的 `cached_input_tokens` 已包含在 `input_tokens`，不要再加一次。Claude 的 `cache_creation_input_tokens` 与 `cache_read_input_tokens` 是独立分量，不能套用同一加法规则。报表偏低时也不能靠重复计算修补，见 [日用量裁剪](testing-and-debugging.md#zisla-token-daily-undercount-root-cause)。

## codex-cli-broken-npm-native-binary

**历史环境故障：** 脚本无执行位会返回 126；npm 包缺架构匹配的可选原生依赖时，PATH 上虽然有 `codex`，`--version` 仍会失败。按顺序验证脚本调用方式、PATH 解析到的程序和原生运行时，必要时选用可信且匹配架构的安装。桌面端仍持有 thread writer 时不能并行恢复同一会话；关闭该会话或用新会话，不手删锁文件。

## macos-case-rename-blocks-checkout

**根因：** `Web/` → `web/` 发生在大小写不敏感的 APFS 上，两种路径可指向同一 inode。`git status` 看似干净，checkout 或 rebase 却把另一种拼写认成将被覆盖的未跟踪目录。先比 inode 和目标提交中的路径拼写。

**处理：** 优先从目标提交新建 worktree，让 Git 按正确拼写检出；需要保留旧分支修改时，备份旧 tip，在新树中重放所需提交，再核对文件内容和磁盘拼写。不要在原工作区直接删除另一种拼写的目录，两者可能是同一个目录。

## zisla-worktree-cleanup-checklist

- 清理前核对 worktree 是否由活跃会话使用、有未提交改动，或承载 [调试服务](macos-runtime.md#zisla-debug-service-single-slot)。如果受控服务指向确实要清理的 worktree，先在该 worktree 按项目流程执行 `make stop`；不在别的 checkout 代停。
- squash 合并后，分支 tip 通常不是 `main` 的祖先。核对 PR 已合并，并检查补丁内容确已进入目标树；不能只用祖先关系判断是否安全。
- 移除 worktree 不等于删除分支。分别处理目录、分支和远端跟踪引用，不清理其他会话的临时 worktree。

## zisla-worktree-bash-must-use-script-files

**历史工具限制：** 部分托管会话无法静态检查 heredoc、多层变量拼装、交互 Git 或复杂命令。遇到工具拒绝时不要原样重试；将操作拆成可以审阅的非交互步骤。较长的 PR 正文使用 UTF-8 文件和 `--body-file`，避免命令替换破坏换行。macOS 工具选项与 GNU 工具不一定相同；引用 shell 通配符，避免被 zsh 先展开。

## git-rewrite-middle-commit-message-no-interactive

**验证约束：** 获准改写非 HEAD 提交的说明时，保留原 tip，从目标父提交开始重放，amend 说明后再按顺序重放其余提交。移动分支前比较新旧 tip 的完整 tree diff，必须为空，并保留共同署名。改写会改变该提交及其后续提交的 SHA 和 CI 对应关系，不应顺手修改共享分支。

## zisla-push-needs-https-proxy

**历史故障：** SSH 22 端口连接偶发中断；HTTP 代理配置不会影响 SSH。只有确认是传输层故障，再换已授权的 HTTPS 连接。使用 URL 而非命名 remote 时，推送成功也不一定更新原有远端跟踪引用，应单独核对远端 SHA 与本地引用。如果确有授权改写远端分支，lease 必须绑定预期远端旧 SHA。
