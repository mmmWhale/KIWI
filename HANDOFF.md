# KIWI 账号切换交接班记录 (`HANDOFF.md`)

- **更新时间**：2026-12-07 01:12 (+08:00)
- **当前所处阶段**：已完成 `PLAN.md` 全部阶段任务（Task 0 ~ Task 10）、UI 防撑破修复，以及本轮 **AI 额度信息时间标注、5 条内配额平衡（1–2 条推文 + 1–3 条新闻）与重置分类纠偏** 升级：
  1. **AI 额度信息精细化**：补全 X Syndication / RSS / Atom / Reddit / Hacker News 全源发布时间解析（`publishedAt: Date?`），在主应用「额度」页与桌面/锁屏小组件统一展示清晰时间戳；
  2. **总量 ≤ 5 条且推文/新闻平衡**：新增 `AIPricingMarketSnapshot.curateQuotaFeed(_:maxTotal:maxTweets:maxNews:)`，去重并按最新时间排序，严格控制在 `1–2` 条推文 + `1–3` 条新闻（总计 ≤ 5 条）；
  3. **纠偏「额度重置预告」误标**：新增 `AINewsCategory.quotaResetCompleted`（`已重置记录`）与 `.resetRule`（`重置机制`）并引入 `resolvedCategory(relativeTo:)` 动态判定，确保已发生或超过 6 小时的旧重置动态与规则指南不再被统一标为「额度重置预告」；
  4. 双 Target (`iphoneos27.2`) 零错误零警告编译通过并已归档提交。
- **接班账号直接入口**：工作区已提交归档，双 Target 零错误零警告构建通过，可直接真机安装验收。

---

## 1. 本轮核心变更摘要

### A. 彻底修复 UI 变形超过屏幕的问题
- **根因**：`FolderBuilderView`、`StyleStudioView`、`QuotaConfigView`、`CountdownAndToolsView` 在单列模式下，`ScrollView` 内层 `VStack` 与 `KIWISurfaceCard` 未锁定 `contentWidth`，导致内部长文案/徽章/`TextField`/`HStack` 横向撑破屏幕宽度；`FolderBuilderView` 预览框内宽与卡片外边距计算不对齐；小组件 `LargeFolderContentView` 标签缺少单格最大宽度上限。
- **修复**：
  - 4 个可滚动 Tab 页的 `ScrollView` 内层 `VStack` 均锁定 `.frame(width: contentWidth)`，单列卡片锁定 `singleColW = max(240, contentWidth - 32)`；
  - `FolderBuilderView` 预览盒改用 `innerMaxW = max(180, availableWidth - 28)` 等比计算，列表行内文区锁定 `.frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)`；
  - `LargeFolderContentView` 网格标签锁定 `.frame(maxWidth: max(20, maxBoxByW))`。

### B. 隐藏 iOS 27 以下的旧设置与流程
- `FolderBuilderView.swift`：在 `#available(iOS 27.0, *)` 下隐藏「优先使用 Universal Links (iOS 18.1+)」开关、`UL 免中转` / `Scheme 直连` 协议标签、应用编辑页的 URL Scheme / Universal Link / AASA 验证 / 旧快捷指令创建流程，以及搜索页旧协议提示；
- `StyleStudioView.swift`：在 `#available(iOS 27.0, *)` 下隐藏旧版「系统时钟跳转桥接（快捷指令名称，可选）」输入框与跳转创建按钮，替换为简洁的 iOS 27 原生直达指引。

### C. 应用内文件夹实时同步读取通过 `RunSystemShortcutIntent` 添加的应用
- 在 `Shared/Models/KIWIModels.swift` 新增 `SyncedSystemShortcutItem`、`SyncedFolderShortcutState`、`KIWISystemShortcutNameMatcher` 与 `LauncherFolder.applyingSyncedShortcuts(_:presetLibrary:)`，保证双 Target 匹配与合并算法 100% 一致；
- 在 `Shared/Models/KIWIStore.swift` 新增 App Group 共享独立原子文件 `kiwi_synced_shortcuts_v1.json`（不与主快照竞态、冷启动后台异步读取）；
- `KIWITimelineProvider.timeline(for:in:)` 每次渲染真实 `KIWIFolderWidgetIntent` 时自动持久化已选 `SystemShortcut` 列表；`KIWIApp` 前台恢复与 `FolderBuilderView.onAppear` 自动拉取更新，在「大文件夹」预览、列表（「原生直达」徽章 + 桌面新增项区 + 一键「自定义图标」）及首页 `WidgetGalleryView` Duo 实时模型中同步展示。

### D. 全部其他小组件统一接入 `RunSystemShortcutIntent`（默认对应应用 + 支持修改）
- 在 `KIWIWidgets/KIWIWidgetIntents.swift` 为全部小组件 Intent 新增 `launchShortcut: SystemShortcut?`（并拆分 `KIWIWeatherWidgetIntent`、`KIWICalendarAppearanceWidgetIntent`、`KIWITodoWidgetIntent` 以便编辑页标题清晰标注默认应用：`天气` / `日历` / `提醒事项` / `时钟` / `Apple Music / 音乐` / `KIWI 额度` 等）；
- 在 `KIWIWidgets/KIWIWidgetBundle.swift` 新增 `.kiwiWidgetLaunchTrigger(entry:fallbackURL:hasInnerButtons:)`：
  - **已绑定/修改 `launchShortcut`**：整卡无内置按钮组件直接包裹 `Button(intent: RunSystemShortcutIntent(shortcut:))`；含交互按钮组件（天气刷新、待办勾选、磁带播控、工作倒计时、额度刷新等）采用底层 `ZStack` 透明 `Button(intent:)`，保证内置按钮优先响应、点击空白区零闪直跳，同时 `.widgetURL(nil)` 防拦截；
  - **未绑定时（默认状态）**：受 Apple iOS 27 SDK 限制，`SystemShortcut` 无公开构造器无法由代码硬编码默认对象，故默认自动保持各自预设对应应用跳转（时钟→系统时钟、天气→系统天气、日历/月历/当日历→系统日历、TODO→系统提醒事项、磁带→音乐应用、其余→对应 KIWI 页面），用户在桌面「编辑小组件」选定后即刻升级为 `RunSystemShortcutIntent` 原生零闪直跳。

### E. AI 额度信息时间标注、5 条内推文/新闻配额与重置状态纠偏
- `Shared/Models/KIWIModels.swift`：
  - 扩展 `AINewsCategory`（含向后兼容解码），新增 `.quotaResetCompleted`（`已重置记录` / 小组件简称 `已重`）与 `.resetRule`（`重置机制` / `机制`）；新增 `AINewsSourceKind`（`.tweet` `推文` / `.news` `新闻`）；
  - 为 `AIMarketNewsItem` 增加 `publishedAt: Date?`、`sourceKind: AINewsSourceKind`、`resolvedCategory(relativeTo:)`（超过 6 小时或含过去式线索的旧重置动态自动转为「已重置记录」）、`formattedTimestampText(relativeTo:)` 与 `compactWidgetTimeText(relativeTo:)`；
  - 新增 `AIPricingMarketSnapshot.curateQuotaFeed(_:maxTotal:maxTweets:maxNews:)`（默认 `5 / 2 / 3`）及 `curatedQuotaNews`；升级 `defaultCuratedXNews()` 为 `v3-*`（2 条推文 + 3 条新闻，均标注 `.resetRule`）。
- `Shared/Services/AIPricingMarketService.swift`：补全 `parseTwitterDate` / `parseISO8601Date` / `parseRSSDate`，为 X Syndication、RSS/Atom、Reddit (`created_utc`)、HN (`created_at`) 均解析真实发布时间与 `sourceKind`，并通过 `classifyNewsCategory(title:summary:publishedAt:sourceKind:)` 在抓取阶段即区分「额度重置预告 / 已重置记录 / 重置机制」。
- `Shared/Models/KIWIStore.swift`：新增旧版 `v2-*` 预设条目迁移至 `v3-*`，确保老缓存卡片不再残留全量「额度重置预告」标签。
- `KIWI/Views/QuotaConfigView.swift`、`Shared/WidgetViews/KIWICreativeModuleViews.swift`、`KIWIWidgets/KIWIWidgetBundle.swift`：主应用卡片与桌面/锁屏小组件统一消费 `curateQuotaFeed` / `curatedQuotaNews`，显示「推文/新闻」来源标签、动态分类徽章与具体时间。

---

## 2. 当前构建状态（已真实编译验证）
- **验证命令**：
  ```bash
  xcodebuild -project KIWI.xcodeproj -scheme KIWI -configuration Debug -sdk iphoneos -derivedDataPath /tmp/kiwi_dd CODE_SIGNING_ALLOWED=NO build
  ```
- **结果**：`KIWIWidgets` 与 `KIWI` 双目标 **`** BUILD SUCCEEDED **`（0 warnings, 0 errors）**；`KIWI.xcodeproj/project.pbxproj`、`Info.plist`、`Entitlements` 均未改动，保持 `IPHONEOS_DEPLOYMENT_TARGET = 18.0`。

---

## 3. 待真机确认清单
1. **UI 布局与防溢出**：在折叠外屏、竖屏单列与展开双屏下依次打开「文件夹」「设置」「额度」「倒计时」四个 Tab，确认所有卡片、按钮与文案完全收敛在屏幕宽度内无变形、无裁切；
2. **iOS 27 以下旧流程已隐藏**：确认「文件夹」的外观设置、应用列表与编辑弹窗内已不再出现 iOS 18.1 Universal Link 开关与旧 Scheme/快捷指令配置项，「设置 → 时钟日历待办」不再显示旧版时钟快捷指令桥接框；
3. **小组件 → 应用内双向同步**：在桌面长按「透明大文件夹」→「编辑小组件」→ 在「零闪直达应用 / 快捷指令」添加微信/小红书/抖音等应用保存，随后切回 KIWI「文件夹」页（及首页 Duo 预览），确认对应应用自动同步显示并标注「原生直达」；
4. **其他小组件默认跳转与可修改直达**：分别点击桌面时钟/天气/日历/待办/磁带/额度小组件确认默认对应应用跳转正常；长按任意小组件 →「编辑小组件」→「点击直达应用」绑定新应用后，确认点击直接通过 `RunSystemShortcutIntent` 零闪跳转，且待办勾选、磁带播控、刷新按钮等内置交互不受影响；
5. **AI 额度信息时间、配额与分类展示**：打开「额度」页点击刷新，确认资讯列表总数 ≤ 5 条且呈 `1–2` 条推文 + `1–3` 条新闻配比、每条卡片均明确标注时间（主应用及桌面/锁屏小组件一致），且已发生/历史重置动态显示为「已重置记录」或「重置机制」而非全部标为「额度重置预告」。

---

## 4. 哪些细节绝对不能动（高压防回归线）
1. **严禁去掉 `ScrollView` 内层 `VStack` 的 `.frame(width: contentWidth)` 与单列卡片 `singleColW` 约束**（否则长文案/`TextField`/徽章会再次导致 UI 撑破屏幕）。
2. **严禁将 `kiwi_synced_shortcuts_v1.json` 合并回 `kiwi_dashboard_snapshot_v2.json` 在 `KIWITimelineProvider` 中整包覆写**（独立小文件可避免并发编辑竞态且零冷启阻塞）。
3. **严禁对含内置交互按钮的小组件用外层 `Button(intent:)` 嵌套包裹**（必须保持 `.kiwiWidgetLaunchTrigger(..., hasInnerButtons: true)` 的底层 `ZStack` 方案，否则会吞掉刷新/播放/待办勾选按钮）。
4. **严禁破坏大文件夹三通道优先级**（`RunSystemShortcutIntent` → 双 Target `KIWILaunchUniversalLinkIntent` → `#000000` 纯黑极速中转），且 `1×1` 模式已绑定 `SystemShortcut` 时 `.widgetURL` 必须为 `nil`。
