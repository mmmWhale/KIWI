# KIWI 账号切换交接班记录 (`HANDOFF.md`)

- **更新时间**：2026-12-12 06:13 (+08:00)
- **当前所处阶段**：已完成 `PLAN.md` 全部阶段任务（Task 0 ~ Task 10），以及最新一轮 5 项 UI 与价格详情精准打磨：
  1. **修复 iPhone Duo 状态圆环 3 种网络态 UI 偏差（对照真机截图 1/2/4）**：Wi-Fi 改回真机一致的底部开口 C 形电量环 + 底部缺口 4 颗弧形蜂窝信号点；关闭 Wi-Fi 与蜂窝数据时若仍有运营商语音信号，新增 `.cellularNoData` 状态显示蜂窝信号条与干净空缺口（不再误显 `wifi.slash` + `无网`）；修正 `cellularbars` `variableValue` 映射使 4G 默认 3 格与真机一致；
  2. **修复媒体播放器中号小组件播控按钮错位变形（对照真机截图 3）**：为 `KIWIWidgetActionCapsule` / `renderActionCapsule` 新增 `fixedWidth`/`fixedHeight`，播控三键改用 `backward.end.fill` / `play.fill|pause.fill` / `forward.end.fill` 统一等高纯图标按钮并加 `.fixedSize()` 防止进度条 `GeometryReader` 挤压变形，同时精简顶栏可视化尺寸防止标题拥挤；
  3. **价格详情卡片标题图标统一移除**：移除「价格行情」Tab 下 4 张卡片标题前的零散图标（`aiPricingPreviewAndControlsCard`、`quotaResetCalendarCard`、`aiQuotaResetNewsCard`、`liveTokenMarketCard` 及 API 榜单切换图标），使全部 6 张价格详情卡片排版统一；
  4. **AI 实时推文清理说明文案 & 重置日历区分 5H/周重置**：移除「仅真实重置事件标为重置标签…」文案；新增 `AIQuotaResetWindowKind`（`.fiveHour` / `.weekly`，含向后兼容解码与自动推断），重置日历支持「全部 / 5H 重置 / 周重置」筛选、日历格内联 `5H` / `周` 微标、详情行双标签及手动标记类型选择；
  5. **移除 Ultra 金标并按同一档次统一排序**：全面移除区域比价、订阅账本与桌面小组件上的黄色 `ULTRA` 金标与特权高亮，新增 `tierSortTuple` / `sortedSubscriptionTiers` 与 `availableRegionalServiceNames` 统一按档次排序（\$200 顶档 → \$60–\$100 进阶档 → \$20–\$30 标准档）；
  6. 双 Target (`iphoneos27.2`) 零错误零警告编译通过，待真机安装验收。
- **接班账号直接入口**：当前全部修复已通过 `xcodebuild` 双目标零错误零警告验证，未执行 `git commit`，待真机确认后可按需提交。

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

### F. 修复透明大文件夹添加 6 个以上原生应用后加载不出图标的问题
- **根因**：
  1. `KIWILargeFolderWidget` 原沿用 `scope: .localOnly`，常规会生成 **4 条相同 `TimelineEntry`**，在「工作倒计时」运行时更会被无辜拉升到 **48 条相同 `TimelineEntry`**，并伴随后台搭车遥测采样。iOS 27 `Button(intent: RunSystemShortcutIntent(shortcut:))` 每条 Entry 都会序列化全量 `SystemShortcut` 负载与透明模式位图，超过 6 个原生应用（`4 × 7+` 或 `48 × 7+` 份）即触发 WidgetKit `chronod` 归档上限 / 扩展 30MB Jetsam 内存红线导致图标丢失；
  2. Clear / Tinted 模式下 `renderSquareDotMatrix` / `renderSymbol` / `renderStyledLabel` 此前无缓存且统一按 `@3x` 渲染，`KIWIWidgetTintedText` 的 `ViewThatFits` 还会为每个应用标签序列化 **2 份 `Image`**；`KIWIFolderIconImageCache` 扩展侧无 `totalCostLimit` 且未限制超大 `customIconData`。
- **修复**：
  - `KIWIWidgets/KIWIWidgetBundle.swift`：拆分 `WidgetRefreshScope`（新增 `.folder` / `.staticLocal` / `.workTimer`），`KIWILargeFolderWidget` 改用 `.folder`（单条 Entry + `policy: .never` + 跳过搭车遥测），仅 `KIWIWorkTimerWidget` 使用 `.workTimer`；在 `KIWILargeFolderWidgetEntryView` 内结合 `widgetFamily` 计算 `visibleSlotCapacity` 传入 `KIWISystemShortcutFolderResolver.resolve`（保持 `1×1` `.widgetURL(nil)` 不变）；
  - `Shared/DesignSystem/DotMatrixRenderer.swift`：为 `renderSymbol`、`renderStyledLabel`、`renderSquareDotMatrix` 增加带 `totalCostLimit` 的 `NSCache` 复用，在 `#if KIWI_WIDGET_EXTENSION` 下对紧凑网格尺寸采用 `@2x` 渲染；为 `KIWIWidgetTintedText` 增加可选 `maxWidth` 参数，已知网格槽宽时仅输出单份 `Image`（严格保留 1:1 字号，仅超宽时按比例收敛）；
  - `Shared/WidgetViews/KIWIModuleViews.swift`：`LargeFolderContentView.folderAppLabel` 透传 `maxWidth: max(20, maxBoxByW)`；`KIWIFolderIconImageCache` 在扩展目标内收紧 `countLimit = 32`、`totalCostLimit = 2MB` 并对 `> 144px` 的自定义图标安全降采样。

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
5. **AI 额度信息时间、配额与分类展示**：打开「额度」页点击刷新，确认资讯列表总数 ≤ 5 条且呈 `1–2` 条推文 + `1–3` 条新闻配比、每条卡片均明确标注时间（主应用及桌面/锁屏小组件一致），且已发生/历史重置动态显示为「已重置记录」或「重置机制」而非全部标为「额度重置预告」；
6. **大文件夹添加 7–16 个原生应用图标稳定性**：在桌面长按「透明大文件夹」（测试 3×3、4×4、2×8 与中号/大号组件，以及 Clear/Tinted 与 FullColor 模式，同时测试「工作倒计时」运行中状态）→「编辑小组件」→「零闪直达应用 / 快捷指令」连续添加 7、9、12、16 个原生应用，确认全部图标即时加载无空白/丢失，点击均可零闪直跳；
7. **小组件双向同步与名称选择器应用数**：确认双 Target 勾选 `group.com.eatsomekiwis.app.widgets`，在桌面安装多个「透明大文件夹」并绑定 `SystemShortcut` 后切回 KIWI「文件夹」与「展厅」预览验证自动同步（以及手动同步按钮），再长按编辑小组件打开「文件夹名称」选择器确认显示真实合并应用数（含 `N 桌面直达`）而非 `0 个应用`；
8. **iPhone Duo 模型 5G 圆环缺口与实时电量/网络 + 首次展开左侧滑动全屏**：在首页「展厅」切换 Wi-Fi / 5G / 4G、插拔充电器，确认模型内电量环、充电态与缺口网络标签实时一致；首次从闭合展开双屏后，直接在左侧列上下滑动，确认平滑切换全屏与恢复导航/侧栏；
9. **AI 价格行情 Ultra / 重置日历 / 非重置分类 / 最新 API 单价**：进入「额度 → 价格行情」，确认 Google AI Ultra / Cursor Ultra / Claude Ultra (Max 20x) 置顶展示，非重置资讯不再标「已重置记录」且无「重置机制」描述，测试「AI 额度重置日历」切换月份/点选日期/手动标记，刷新核对最新旗舰模型 API 单价；
10. **极简歌词播放器与统一倒计时点阵字体**：在桌面与 App 预览验证小/中/大号新播放器布局、上一首/下一首切换与 Apple Music / LRCLIB 歌词显示；核对「倒计时」页及桌面/锁屏倒计时、工作计时器数字均统一为点阵字体；
11. **下班倒计时去声景与文案验证**：点击「倒计时」页与桌面小组件的「下班倒计时」，确认不再自动开启专注声景、页面无磁带机提示横幅、所有按钮与标题均显示「下班倒计时」；
12. **iPhone Duo 图标与信号强度同步**：对比真实 iPhone Duo 顶栏及右侧竖向 Liquid Glass 侧栏，确认模型图标与真实一致，切换 Wi-Fi 强弱信号与 5G/4G/无网、插拔充电器，确认圆环内信号格数与网络标签实时联动；
13. **Ultra 双档位 & API 刷新与高调用量榜单切换**：在「额度 → 价格行情」确认已移除 Ultra 金标且同档次（\$200 顶档 → \$60–\$100 进阶档 → \$20–\$30 标准档）整齐排序；所有价格详情卡片标题无零散图标；AI 实时推文已移除「仅真实重置…」文案；重置日历可清晰区分并筛选 `5H 重置` 与 `周重置`；
14. **真机截图 4 项 UI 复核**：分别在 Wi-Fi、仅蜂窝语音（关闭 Wi-Fi 与数据）、4G/5G 下核对 Duo 模型圆环（Wi-Fi 底部开口 + 4 颗蜂窝点、无数据仅蜂窝条无「无网」、4G 信号格数与真机一致），并核对中号播放器三枚播控按钮等高对齐、无文字挤压与顶栏不拥挤。

---

## 4. 哪些细节绝对不能动（高压防回归线）
1. **严禁去掉 `ScrollView` 内层 `VStack` 的 `.frame(width: contentWidth)` 与单列卡片 `singleColW` 约束**（否则长文案/`TextField`/徽章会再次导致 UI 撑破屏幕）。
2. **严禁将 `kiwi_synced_shortcuts_v1.json` 合并回 `kiwi_dashboard_snapshot_v2.json` 在 `KIWITimelineProvider` 中整包覆写**（独立小文件可避免并发编辑竞态且零冷启阻塞）。
3. **严禁对含内置交互按钮的小组件用外层 `Button(intent:)` 嵌套包裹**（必须保持 `.kiwiWidgetLaunchTrigger(..., hasInnerButtons: true)` 的底层 `ZStack` 方案，否则会吞掉刷新/播放/待办勾选按钮）。
4. **严禁破坏大文件夹三通道优先级**（`RunSystemShortcutIntent` → 双 Target `KIWILaunchUniversalLinkIntent` → `#000000` 纯黑极速中转），且 `1×1` 模式已绑定 `SystemShortcut` 时 `.widgetURL` 必须为 `nil`。
5. **严禁将 `KIWILargeFolderWidget` 改回多条目定时时间线（如 `.localOnly` 4~48 条 Entry）**：静态大文件夹必须维持 `.folder` 单条目 + `policy: .never`（由 App 修改配置或编辑小组件按需重载），否则添加 7–16 个 iOS 27 `SystemShortcut` 时会再次触发 WidgetKit 归档超限丢图标。
