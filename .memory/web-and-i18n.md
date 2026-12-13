# 官网与 i18n

## zisla-web-i18n-verification-toolchain

`createCatalog` 的英文兜底和 `DeepPartial` 会掩盖缺字段，`tsc` 通过不等于译文完整。可用 esbuild 在内存里将 TypeScript catalog 打包交给 Node，逐语言对比键路径、类型、数组长度、非空值、占位符和必要的 HTML 标签；与英文完全相同的文案应与品牌等合理例外分开检查。

网页内容在客户端渲染，`curl` 得到的 HTML 壳不能验证语言切换。用 Playwright 等待页面渲染并检查语言、方向和可见内容；若环境没安装配套浏览器，可用本机 Chrome 的 `channel="chrome"`，不是项目的硬性要求。

## zisla-web-i18n-bundle-size

**2026-09 历史测量：** 17 份 catalog 静态引入时入口 gzip 为 133.41 kB；改成按 locale 动态加载并缓存已完成及在途请求后，入口降至 9.87 kB。后者只是入口大小，不能视为整页首屏的总量。

**约束：** 新增语言应补对应 loader，保持 `siteLocales` 和 macOS 的 `AppLanguage` 集合一致，不把 catalog 改回全量静态引入。切换语言先加载再渲染，并防止过期的异步请求覆盖较新的选择。官网入口见 [语言定义](../web/src/locales.ts)。

## zisla-i18n-tests-can-load-lproj

`ZislaTests` 能从 `Bundle.module` 读取打包的 `.lproj`。用 `AppLocalization.string/format` 对实际译文做断言，才能证明运行时未走原文兜底；另外可通过 `#filePath` 找到资源，逐语言核对调用点使用的键。间接由枚举产生的键应显式列出，不只扫描直传字符串。

## zisla-i18n-gap-detection-method

macOS 共享表用简体中文原文作键，缺键可直接回显原文。先取各语言键的并集，再逐表查缺口；只拿简体中文表当基准会漏报。比对时处理转义换行，资源中仍保留正确转义。

回查源码时，先判断辅助函数是否已负责本地化，再检查共享表和 KeyboardKit 对应表。匹配串、词库和语言自称不一定是 UI 文案，不要把所有中文字符串都判为缺译。现有公开文档的语言入口见 [多语言文档](../docs/locales/README.md)。
