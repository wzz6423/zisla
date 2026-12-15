# 发布与更新

发版操作以 [发布指南](../mac/Docs/releasing.zh-CN.md) 和 [发布技能](../skills/zisla-release/SKILL.md) 为准。本页记录历史故障和如何验证，不代表线上现状。

## zisla-sparkle-feeds-all-404

**历史：** 2026-09-04，旧版本资产缺 appcast，永久 feed 位也为空，线上更新返回 404。2026-09-06，两个站点的 Release 通道各三份 feed 修复并通过验签，以及从 0.0.1 升到 0.1.7 的端到端验证。同日两个站点的 Preview 通道仍没有永久 release，六份 feed 均为 404；当时决定等正式发布预览版时再补齐。

**发版验证：** 按平台、通道、架构检查 HTTP、XML、唯一更新项和对应架构的 ZIP；另用安装包内置公钥校验 ZIP 签名和长度。仓库的 [Release Feeds 工作流](../.github/workflows/release-feeds.yml) 有常驻校验；若 runner 无法访问某个镜像，不能把另一端通过当作双端都通过。

## zisla-release-tag-naming

**约定：** 版本标签用 `vX.Y.Z` / `vX.Y.Z-preview.N`，不要使用 `release/` 前缀。旧前缀会改变资产下载路径，使打包脚本的默认 URL 与实际发布不符。`preview` 是永久 feed 宿主，不是版本标签；官网 Preview 下载入口应指向版本发布页。以 [更新通道说明](../skills/zisla-release/references/update-channels.md) 为准。

## gitee-release-tag-ops

**2026-09 实测的 API 差异：**

- 更新 release 的 `tag_name` 连带重命名底层 Git tag，下载链接随之变更；更新前保留原有名称、说明和预发布标记。GitHub 删除 release 后可保留 tag，而 Gitee 网页端的删除曾连带删除 tag；撤回后要分别核对。
- 查询不存在的 release 可以得到 HTTP 200 和 `null`，不能只凭状态码判断。创建 tag 偶尔报「已存在」，创建 release 也曾在成功写入后返回不能解析的 JSON；遇到这些响应先查实际对象，避免重复创建。资产列表可用独立附件端点解析。
- API v5 当时没有可用的删 tag 端点。附件名取文件 basename，显示标签不能代替实际文件名。刷新永久 feed 时，先确认新附件已上传，再按 ID 删除旧附件，避免下载空窗。
- Gitee 响应没有附件下载次数；GitHub 的计数只能作为跨站总量下限。历史旧版本附件也曾因容量限制被清理，依据下载链接前应核对资产是否仍在。

## zisla-sparkle-local-e2e-update-test

**验证方法：** [本地安装测试](../mac/Tests/ZislaTests/SparkleLocalInstallIntegrationTests.swift) 由 `ZISLA_RUN_LOCAL_INSTALL_TESTS=1` 开启。用数字回环 HTTP、临时 EdDSA 密钥和临时 host bundle 走真实下载、验签、解包及原地替换。宿主不运行可避免测试进程被要求退出；必须写入临时公钥，不能使用生产签名材料。必要时另验证实际打包并重签后的 framework，先确认探针加载的路径正是包内副本。

**历史缺陷：** `*.app/` 曾忽略 vendor framework 内的 `Updater.app`，安装器无法启动。只跑 `codesign --verify --deep --strict` 不够：缺失的嵌套 bundle 没有对象可遍历。现有 [配置测试](../mac/Tests/ZislaTests/SparkleUpdateConfigurationTests.swift) 与 [打包脚本](../mac/Scripts/build-app.sh) 同时检查安装器是否存在；移除安装器作为反向对照时，更新应停在安装阶段，原版本不变。

## zisla-sparkle-live-feed-e2e-test

**额外覆盖：** 线上 feed 测试能发现镜像不可达、架构不匹配和生产签名与内置公钥不匹配；本地回环不能替代这些检查。签名校验只需发布包字节、appcast 签名和内置公钥，不用读取私钥。

**隔离要求：** 历史测试从应用副本构造旧版，分开 bundle ID 和 `ZislaApplicationSupportDirectory`；只换 bundle ID 不会隔离正式数据库。测试构建按显示名挡第二实例时，要在专用测试环境按项目支持的方式启动。确认缓存 ZIP 的架构、解包和签名状态后正常退出，让更新有机会替换宿主；强行结束进程不能验证安装。升级后的副本可能恢复正式 bundle ID，不应再运行；只清理本次创建的副本和测试状态。

## zisla-sparkle-update-clears-quarantine

**2026-09-05 实测：** 干净宿主和预先带 quarantine 属性的宿主各跑一轮。升级后 bundle 与主程序均无该属性，严格签名校验通过。反向对照须先证明确实能检出预置属性。将首次安装的 Gatekeeper 提示与 Sparkle 升级后的属性状态分开；这不是所有发行方式的系统保证。

## zisla-sparkle-ed25519-key-locations

**签名一致性：** 发版前将发行签名密钥导出的公钥与 `mac/Resources/Info.plist` 的 `SUPublicEDKey` 比对，核对时只输出公钥。签错的表现可以是客户端发现更新并下载完，却无法安装。密钥位置、标识与生产签名材料不进入仓库。

## zisla-homebrew-tap-cask-withdrawn

**历史：** v0.1.6 安装包不含 Sparkle；当时短暂从 tap 撤下 cask，等 v0.1.7 和相应 feed 验证后再恢复。仓库内的 [cask 源](../Casks/zisla.rb) 保留，与官网下载版本保持一致。Preview 不进入正式 tap。

**`auto_updates true`：** 自 Homebrew 5.1.6 起的默认非 greedy 升级可用应用内版本兜底。显式或 greedy 升级比较 Homebrew 记录的安装版本，Sparkle 原地更新不会同步这份记录；若 tap 落后，可能把应用降回 tap 版本。

## zisla-duplicate-sparkle-updater

**根因：** KeyboardKit 的默认参数曾在调用方隐式创建第二个 `SPUUpdater`，不使用架构专用 feed。两实例争同一个待安装位置，arm64 可能被 universal 包替换。旧实现只在 Release 启动第二实例，Debug 通过不能排除问题。

**修复：** [zisla#54](https://github.com/wzz6423/zisla/pull/54) 移除了 KeyboardKit 的安装路径及 Sparkle 依赖，不影响主应用的更新器。回归优先确认 `SPUUpdater` 的数量、构造链和 `Package.swift` 依赖；只匹配同名 `products` 记录无法约束目标依赖。

## macos-tcc-selfsigned-cert-survives-update

**2026-09-06 隔离探针：** 旧 ad-hoc 签名的 designated requirement 绑定 cdhash，更新后二进制变更会使旧 TCC 授权失配。稳定 bundle ID 配同一张自签名证书时，探针能跨两个 cdhash 保留 AX 授权；ad-hoc 重签的反例则失去授权。须通过 LaunchServices 正常启动授权探针，防止继承已获权限终端的责任进程而产生假阳性。

**边界：** 两种签名在同一试验中均未获 Gatekeeper 接受；授权稳定不等于公证通过。当时没有验证从旧 ad-hoc 安装自动迁移到新证书签名，不能把探针结果写成正式升级承诺。
