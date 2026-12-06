# 大文件夹组件防闪屏与全链路冷/热启动提速计划 (`PLAN.md`)

## 1. 目标与覆盖范围
彻底解决「透明大文件夹」桌面小组件（`KIWILargeFolderWidget`）及 `KIWI` 宿主本体在 **冷启动 / 热启动 × 被启动目标应用 / KIWI 本体应用** 四象限下的闪白屏、二次闪屏（跳出主界面快照）、小尺寸点击失效及首帧阻塞问题。

### 四象限优化指标
| 场景象限 | 冷启动 (进程未驻留内存) | 热启动 (进程驻留后台/挂起) |
| :--- | :--- | :--- |
| **A. 被启动目标应用**<br>*(从桌面文件夹组件点击图标)* | 1. 支持 Universal Links 的应用：SpringBoard 系统级直拉目标 App，**0 唤醒 KIWI / 0 唤醒 Widget 扩展 / 0 闪屏**；<br>2. 仅支持 URL Scheme 的应用：深邃暗色零色阶过渡（或同步模糊壁纸），首帧前直发跳转，**杜绝浅色模式闪白屏**与提前挂载 `MainTabView`。 | 1. Universal Links 应用：系统级 0ms 直达；<br>2. Scheme 应用：消除“先放大 KIWI 主界面快照 -> 切纯色遮罩 -> 再跳目标 App”与“`240ms` 转场未完提前闪现主界面”的**二次闪屏**。 |
| **B. KIWI 本体应用**<br>*(直接点桌面 KIWI 图标 / 后台切回)* | 消除 `LaunchBackground`（白灰 `#F2F2F7`）到深色主界面的**刺眼闪白屏**；消除无条件 `12ms` 首帧睡眠空等；未访问 Tab 惰性构建背景树，降低首帧约 70% 容器开销。 | 从后台切回或中转完成后再次打开 KIWI 本体：**100% 秒开真实主界面**（绝不卡在纯黑/伪装遮罩），前后台恢复零主线程卡顿。 |

---

## 2. 原子任务拆解清单（按序逐项确认、单步实施、逐项提交）

### 前置基线（建议优先执行）
- [x] **Task 0：工作区既有未提交改动基线归档（Checkpoint Commit）**
  - **背景**：当前工作区存在上一账号遗留的 23 个已修改文件（+5381 / -1184 行，含磁带组件、AI 价格行情、文件夹名称选择器、初步 UL 目录等），经本轮 `xcodebuild` 验证双 Target 均 **0 错误 0 警告编译通过**。
  - **动作**：在开始本专项修改前，先将现有工作区做一次基线提交（或按需整理提交），确保后续 Task 1–6 每一步的 `git diff` 纯净最小、可随时独立回滚。

---

### 阶段一：消除浅色/深色色阶跳变闪白屏（覆盖本体冷启动 + Scheme 冷热中转）
- [x] **Task 1：统一 UIKit 启动屏、Window 底色与暗色外观（零闪白屏基座）**
  - **根因**：
    1. `KIWI/Assets.xcassets/LaunchBackground.colorset/Contents.json` 当前将浅色模式设为了刺眼亮灰白 `#F2F2F7`，且 `KIWIRelayCamouflagePlaceholderView` 使用 `.systemGroupedBackground`；
    2. `KIWI/Info.plist` 未配置 `UIUserInterfaceStyle = Dark`，导致日间浅色系统下 `UILaunchScreen` 与 `UIWindow` 先以亮白灰铺满全屏，随后切换到深色应用（如抖音/B站/Spotify）或挂载 KIWI 深色主界面（`#0A101E`）时产生剧烈白转黑闪屏。
  - **涉及文件**：
    - `KIWI/Info.plist`
    - `KIWI/Assets.xcassets/LaunchBackground.colorset/Contents.json`
    - `KIWI/KIWIApp.swift`（仅 `KIWIRelayCamouflagePlaceholderView` 与 `window.backgroundColor` 常量对齐）
  - **修改方案**：
    - 在 `KIWI/Info.plist` 增加 `UIUserInterfaceStyle = Dark`（与 KIWI 全局深色点阵设计语言严格一致）；
    - 将 `LaunchBackground.colorset`（Universal & Dark）、`UIWindow.backgroundColor` 与 `KIWIRelayCamouflagePlaceholderView` 默认底色统一为 KIWI 原生深邃黑曜色 `#060A14`（与 `KIWIMainRootContainerView` 底色零色阶差；当用户开启「同步本机壁纸」时仍优先无动画叠加以缓存的 18KB 模糊壁纸 `cachedRelayBackdropImage`）。
  - **验收标准**：
    - **编译验证**：`KIWI` 与 `KIWIWidgets` 双目标 0 错误 0 警告通过；列出 `Info.plist` 变更核对项。
    - **真机确认**：手机处于系统「浅色模式」下冷启动 KIWI 本体、以及从文件夹点击微信/抖音时，全过程无任何白屏/亮灰屏闪现。
  - **建议提交**：`fix(launch): lock dark launch screen and window backdrop to eliminate light-mode white flash`

---

### 阶段二：被启动应用免唤醒直达与小尺寸文件夹全图标可点（Widget 侧提速）
- [x] **Task 2：Universal Links 升级为系统原生 `OpenURLIntent` 零扩展唤醒直跳 + 修复 `1×1` 绕过问题**
  - **根因**：
    1. `Shared/WidgetViews/KIWIModuleViews.swift` 当前通过自定义 `KIWILaunchUniversalLinkIntent` 包裹跳转，点击时系统需先 XPC 唤醒 `KIWIWidgets` 扩展进程执行 `perform()` 再返回 `OpenURLIntent`，冷启动扩展白白增加 40–90ms 延迟；而 iOS 18.0+ SDK 中 `OpenURLIntent` 本身即为 `SystemIntent : AppIntent`，可直接传给 `Button(intent: OpenURLIntent(universalURL))` 由 SpringBoard 零进程唤醒直拉目标 App！
    2. `KIWIWidgets/KIWIWidgetBundle.swift` 中 `1×1` 模式整卡 `.widgetURL` 硬编码了 `first.widgetRelayLaunchURL`，边缘点击会绕过 Universal Link 强行唤醒 KIWI。
  - **涉及文件**：
    - `Shared/WidgetViews/KIWIModuleViews.swift`
    - `KIWIWidgets/KIWIWidgetBundle.swift`
    - `Shared/Services/RefreshIntent.swift`（保留 `KIWILaunchUniversalLinkIntent` 符号兼容桌面已驻留旧时间线，避免旧快照点击失灵）
  - **修改方案**：
    - 在 `LargeFolderContentView.folderAppLaunchTrigger` 中，当 `preferUniversalLinks == true` 且命中 `resolvedUniversalLinkURL` 时，直接使用原生 `Button(intent: OpenURLIntent(universalURL))`；
    - 在 `KIWILargeFolderWidget` 的 `1×1` 整卡 `.widgetURL` 计算中，若首应用支持 Universal Link 且开启了免唤醒直跳，避免用 `kiwi://launch` 覆盖内部 `OpenURLIntent` 按钮。
  - **验收标准**：
    - **编译验证**：双目标 0 错误 0 警告通过。
    - **真机确认**：点击文件夹中的飞书、钉钉、知乎、Apple Music、地图、App Store、ChatGPT、YouTube、Telegram 等支持 UL 的应用，冷/热状态均直接打开目标 App，后台多任务卡片中甚至不会唤醒产生 KIWI 进程。
  - **建议提交**：`perf(widgets): use direct system OpenURLIntent for zero-extension-wakeup universal link launches`

- [x] **Task 3：修复 `.systemSmall`（小号 `2×2` / `1×2`）文件夹组件 Scheme 图标点击失效并优化 Intent 直通中转**
  - **根因**：
    - Apple WidgetKit 限制 `.systemSmall` 小组件**不支持多个 `Link(destination:)` 分区热区**（所有 `Link` 点击均被 SpringBoard 忽略并回退到整卡 `.widgetURL`，导致小号 `2×2` / `1×2` 文件夹点击微信/支付宝/相机时错误打开了 KIWI 的「文件夹编辑页」而非目标 App）；唯独 `Button(intent:)` 在 `.systemSmall` 上支持独立多热区点击！
    - 同时在 iOS 26 / 27 SDK 中 `openAppWhenRun` 已标记弃用，推荐配合 `supportedModes: IntentModes = [.foreground(.immediate)]`。
  - **涉及文件**：
    - `Shared/Services/RefreshIntent.swift`
    - `Shared/WidgetViews/KIWIModuleViews.swift`
    - `KIWI/KIWIApp.swift`（为 `KIWILaunchRelayCoordinator` 暴露供前台 Intent 直接调用的同步入口）
  - **修改方案**：
    - 在 `RefreshIntent.swift` 新增双 Target 共享的 `KIWILaunchAppRelayIntent: AppIntent`（iOS 26+ 使用 `supportedModes = [.foreground(.immediate)]` 并兼容 iOS 18 `openAppWhenRun = true`），在宿主端 `#if !KIWI_WIDGET_EXTENSION` 的 `perform()` 内第一行直接 `@MainActor` 触发 `KIWILaunchRelayCoordinator.shared.interceptOrOpenDirect(...)`；
    - 在 `LargeFolderContentView` 中针对 `.small` 尺寸（无 Universal Link 的图标）使用 `Button(intent: KIWILaunchAppRelayIntent(...))`，确保 `1×2` 与 `2×2` 小号文件夹的每个应用图标 100% 独立精准响应；中/大/超大尺寸继续保持最优中转路径并消除弃用 API 隐患。
  - **验收标准**：
    - **编译验证**：双目标 0 错误 0 警告（含无 iOS 26/27 `openAppWhenRun` 弃用警告）。
    - **真机确认**：桌面添加小号（Small）`2×2` 或 `1×2` 透明大文件夹，放入微信、支付宝、小红书、系统相机，逐个点击均准确拉起对应 App，不再误跳 KIWI 文件夹编辑页。
  - **建议提交**：`fix(folder-widget): support per-app scheme launch on systemSmall widgets via immediate foreground AppIntent`

---

### 阶段三：消除热启动二次闪屏与转场中途露底（宿主中转状态机收敛）
- [x] **Task 4：重构 `KIWILaunchRelayCoordinator` 转场时序，根治热启动“二次闪屏”与 `240ms` 提前露底**
  - **根因**：
    1. 当前 `openFirstAvailable` 在 `UIApplication.shared.open` 回调 `success == true` 后仅延迟 **`240ms` / `320ms`** 就在主线程执行 `mountMainUIImmediate()` 与 `setRelayingImmediate(false)`。但 iOS SpringBoard 跨应用缩放过渡动画约需 **`380–450ms`**，导致转场动画后半段 `MainTabView` 突然恢复 `opacity = 1` 闪出一帧主界面，且冷中转时在 `240ms` 处触发 `KIWIStore.shared` 初始化抢占主线程帧率；
    2. 热启动中转时，前后台切换与安全兜底计时器（`0.48s`）边界处理不够严密，若系统弹窗确认（如首次“是否中转打开某某应用”）停留超过 `0.5s`，遮罩会提前消失露出主界面再跳走。
  - **涉及文件**：
    - `KIWI/KIWIApp.swift`
  - **修改方案**：
    - **严格以 `scenePhase == .background` 作为正常中转成功后的唯一退遮罩与静默预热时机**：一旦 `UIApplication.shared.open` 返回 `success == true`，保持轻量伪装层静止不动直到系统真正将 KIWI 切入 `.background`，在 `.background` 回调内再同步 `setRelayingImmediate(false)` + 挂载/保持 `MainTabView`，既彻底杜绝转场动画期间露底闪屏，又保证后台多任务卡片快照与下次点开 KIWI 本体 100% 是真实主界面；
    - 若 `UIApplication.shared.open` 全部候选 URL 返回 `false`（应用未安装），立即恢复主界面并跳至对应回退 Tab；若系统弹出首次打开确认框（`scenePhase == .inactive`），挂起超时计时器，待回到 `.active` 且未跳走时再平滑恢复主界面。
  - **验收标准**：
    - **编译验证**：双目标 0 错误 0 警告。
    - **真机确认**：连续多次（冷启动第 1 次 + 热启动第 2/3/4 次）从桌面文件夹点击微信、支付宝、小红书、未安装应用、首次弹窗确认应用：转场尾部零主界面闪现；随后从桌面或后台上滑多任务切回 KIWI 本体，100% 正常展示完整主界面（无黑屏卡死）。
  - **建议提交**：`fix(relay): hold camouflage strictly until scene backgrounds to eliminate mid-transition UI flash`

---

### 阶段四：KIWI 本体冷/热启动提速与文件夹渲染/IO 减负
- [x] **Task 5：消除 KIWI 本体冷启动首帧空等、惰性化未访问 Tab 容器并移除无条件组件重载**
  - **根因**：
    1. `KIWIRootSceneView` 当前为了等待可能的 `.onOpenURL` 无条件执行 `Task.yield()` + `12ms` 睡眠，导致用户正常冷启动点击 KIWI 本体时，首帧先渲染空背景，第二帧才开始挂载 `KIWIStore` 与 `MainTabView`（两段式跳变 + 启动变慢）；
    2. `MainTabView.swift` 在首帧同时实例化全部 5 个 `Tab` 的 `KIWINavigationTabHost`（5 套 `NavigationStack` + 5 套 `GeometryReader` + 5 套多层渐变 `SimulatedHomeWallpaper`），而用户首帧仅看第 1 个 Tab（主页）；
    3. `KIWIApp.swift:542` 每次冷启动 `650ms` 后无条件调用 `WidgetCenter.shared.reloadTimelines(ofKind: "KIWILargeFolderWidget")`，浪费每日刷新预算并引起回桌面时文件夹闪动。
  - **涉及文件**：
    - `KIWI/KIWIApp.swift`
    - `KIWI/Views/MainTabView.swift`
  - **修改方案**：
    - 使用标准轻量 `@UIApplicationDelegateAdaptor`（**严禁替换 `UISceneDelegate`**，仅在 `application(_:configurationForConnecting:options:)` **只读检查** `options.urlContexts` 是否包含 `kiwi://launch` 标记到 `KIWILaunchRelayCoordinator`，返回系统默认 `UISceneConfiguration` 不做任何委托替换！）：
      - 若**不是**中转启动（即用户正常点开 KIWI 本体）：`hasMountedMainUI` 在 **第 0 帧直接为 `true`**，零等待直接渲染 `MainTabView` 首帧！
      - 若**是**冷启动中转启动：第 0 帧即锁定 `isRelaying = true`（零主界面构建开销），最快速度直发 `UIApplication.shared.open`！
    - 在 `MainTabView.swift` 中，保持 5 个原生 `Tab(...)` 声明不变（100% 兼容 iOS 27 Duo 右侧竖向侧栏），仅对 `isTabMounted(tab) == false` 的未访问 Tab 延迟构建内部 `GeometryReader` 与 `SimulatedHomeWallpaper`（点击切换 Tab 的同一帧 `selectedTab == tab` 立即为 `true`，零白屏、零延迟，首帧图层树减少约 70%）；
    - 移除 `KIWIApp.swift` 中冷启动无条件 `reloadTimelines(ofKind: "KIWILargeFolderWidget")`。
  - **验收标准**：
    - **编译验证**：双目标 0 错误 0 警告。
    - **真机确认**：
      1. 杀后台冷启动点击 KIWI 本体图标：首帧直接呈现完整主页，无两段式跳变，iPhone Duo 右侧竖向侧栏（Vertical Bar）5 个 Tab 图标与切换完全正常；
      2. 杀后台冷启动点击桌面文件夹 Scheme 应用：不初始化 `KIWIStore` / `MainTabView` 即瞬间拉起目标应用。
  - **建议提交**：`perf(startup): zero-delay host cold start via read-only launch option check and lazy unvisited tab hosts`

- [x] **Task 6：大文件夹组件 `11×11` 点阵图标静态缓存、Timeline 去阻塞与持久化写盘瘦身**
  - **根因**：
    1. `DotMatrixFolderSymbolGlyph` 每次视图求值都对每个图标重复解析 11 行字符串并居中计算 121 个 Float（4×4 文件夹单次渲染重复计算 16 次）；
    2. `KIWITimelineProvider` 在刷新大文件夹（`scope == .localOnly`）时，若遥测超过 25s 会先同步 `await sampleLiveAsync()`（阻塞约 120ms+）再返回文件夹 Timeline；
    3. `KIWIStore.persistSnapshotLocked` 在成功写入 App Group 原子 JSON 文件后，仍把包含全部文件夹自定义图片 Base64 的整包 JSON 同步重复写入 `UserDefaults.standard`，加重主应用冷启动 `cfprefsd` 负担。
  - **涉及文件**：
    - `Shared/WidgetViews/KIWIModuleViews.swift`
    - `KIWIWidgets/KIWIWidgetBundle.swift`
    - `Shared/Models/KIWIStore.swift`
  - **修改方案**：
    - 为 `DotMatrixFolderSymbolGlyph` 手绘 `11×11` 预设图案增加 `NSLock` 保护的进程级静态权重缓存字典 `[String: [Float]]`，首次计算后 O(1) 零分配读取；
    - 在 `KIWITimelineProvider` 中，当 `scope == .localOnly` 时立即返回本地快照 Timeline，将顺带遥测更新改为非阻塞异步 `Task`（文件夹改名/换布局后桌面刷新立竿见影）；
    - 在 `KIWIStore.persistSnapshotLocked` 中，当 App Group 原子 JSON 文件成功写入时不再重复将整包快照写入 `UserDefaults.standard`（保留 `loadSnapshotLocked` 中的旧 `UserDefaults.standard` 读取回退，并在后台异步清理历史冗余大键）。
  - **验收标准**：
    - **编译验证**：双目标 0 错误 0 警告。
    - **真机确认**：在「大文件夹」页切换排列比例（1×1 / 2×4 / 4×4 / 纯点阵名）或改名后回到桌面，小组件瞬时更新且 Clear / Tinted / FullColor 三种桌面渲染模式显示 100% 正常。
  - **建议提交**：`perf(folder): cache 11x11 dot-matrix glyphs, unblock local widget timelines, and slim snapshot I/O`

---

### 阶段五：真机首轮实测反馈闭环修复（已定位并修复）
- [x] **Task 7：修复 Instagram 等支持 Universal Link 应用点击无响应（“支持则直接跳转，不支持则中转跳转”）**
  - **真机问题**：Task 2 将 `KIWILaunchUniversalLinkIntent` 替换为 `Button(intent: OpenURLIntent(universalURL))` 后，WidgetKit 静默拦截了非宿主域名的外部 `OpenURLIntent`，且原 `KIWILaunchUniversalLinkIntent` 被包裹在 `#if KIWI_WIDGET_EXTENSION` 内未写入主包 `Metadata.appintents` 并误加了 `supportedModes = [.background]`，导致 Instagram、YouTube、X 等 UL 应用点击无响应。
  - **涉及文件**：`Shared/Services/RefreshIntent.swift`、`Shared/WidgetViews/KIWIModuleViews.swift`、`Shared/Models/KIWIModels.swift`
  - **修复方案**：恢复 `Button(intent: KIWILaunchUniversalLinkIntent(...))`，移除 `#if KIWI_WIDGET_EXTENSION` 使其在 `KIWI` + `KIWIWidgets` 双 Target 同步注册 `Metadata.appintents`，保持 `openAppWhenRun = false`（不唤醒 KIWI）并通过 `OpensIntent`（`OpenURLIntent(url)`）直拉支持 UL 的应用；不支持 UL 的应用自动走极速中转。

- [x] **Task 8：彻底消除中转跳转“先蓝屏再跳转”（`#000000` 纯黑关像素 + 修复 400ms 冷中转卡顿 + 禁止后台蓝壁纸快照）**
  - **真机问题**：
    1. `#060A14` 在 OLED 屏呈明显海军蓝（“蓝屏”），且中转退入 `.background` 时预挂载了默认“极光丝绸”蓝色壁纸的 `MainTabView` 快照；
    2. `KIWIHostLaunchAppDelegate.configurationForConnecting` 在 `UIScene` 连接前过早调用了 `interceptIfNeeded`，导致 `UIApplication.shared.open` 失败并写入 `lastHandledKey` 屏蔽了随后的 `.onOpenURL`，被迫等满 400ms 缩放动画到 `.active` 才重试跳转。
  - **涉及文件**：`KIWI/Assets.xcassets/LaunchBackground.colorset/Contents.json`、`KIWI/KIWIApp.swift`
  - **修复方案**：
    1. `LaunchBackground.colorset`、`UIWindow.backgroundColor` 与 `KIWIRelayCamouflagePlaceholderView` 全部改为 `#000000` 纯黑（OLED 像素物理关闭）；
    2. `configurationForConnecting` 改为只调 `prepareColdRelayBackdrop()`（不提前 `open`、不污染 `lastHandledKey`），让 `.onOpenURL` 在场景连接瞬间第 1 行直接发出 `open`，并增加 `35ms` 极速挂载期重试；
    3. 中转会话进入 `.background` 时保持 `#000000` 纯黑快照（不预挂载蓝色 `MainTabView`），仅当用户直接点开 KIWI 本体回到 `.active` 时即时挂载展示主界面。

---

### 阶段六：接入 iOS 27 `RunSystemShortcutIntent` 系统级零闪直达（方案 B）与全组件/UI 闭环
- [x] **Task 9：在现有「透明大文件夹」接入 iOS 27 `RunSystemShortcutIntent` 混合直达槽位**
  - **目标**：让微信、支付宝、小红书、抖音、淘宝、B站等无 Universal Link 的应用以及任意系统快捷指令，也能在小组件上通过 iOS 27 原生 `SystemIntent` 实现 **100% 零唤醒 KIWI 宿主、零黑屏中转、零闪屏直达**，同时无缝兼容主应用内配置的文件夹布局、点阵图标与未绑定回退通道。
  - **涉及文件**：
    - `KIWIWidgets/KIWIWidgetIntents.swift`
    - `KIWIWidgets/KIWIWidgetBundle.swift`
    - `Shared/WidgetViews/KIWIModuleViews.swift`
    - `KIWI/Views/FolderBuilderView.swift`
  - **修改方案**：
    1. 在 `KIWIWidgetIntents.swift` 新增 `WidgetSystemShortcutMode`（`smartHybrid` 智能混合默认 / `shortcutsOnly` 仅展示所选直达项）与类型擦除安全容器 `KIWIAnyEquatableSendableBox`，并在 `@available(iOS 27.0, *)` 的 `KIWIFolderWidgetIntent` 中增加可选集合参数 `@Parameter(..., size: IntentCollectionSize(min: 0, max: 16)) var systemShortcuts: [SystemShortcut]?`；
    2. 在 `KIWIWidgetBundle.swift` 实现 `SystemShortcut` 标题清洗（自动剥离 `"打开“...”"` / `"Open ..."` 前缀）、中英双语别名匹配与 `KIWIStore.presetAppLibrary` 预设图标自动合成（抽取为双 Target 共享的 `KIWISystemShortcutNameMatcher`）；
    3. 在 `LargeFolderContentView.folderAppLaunchTrigger`（`KIWIModuleViews.swift`）最优先级分支接入 `Button(intent: RunSystemShortcutIntent(shortcut: shortcut))`，并修复 `1×1` 模式已绑定 `SystemShortcut` 时的 `.widgetURL(nil)` 防拦截。

- [x] **Task 10：修复 UI 宽度溢出变形、隐藏 iOS 27 以下旧流程、主应用同步读取 `SystemShortcut` 应用、全部小组件统一接入可修改直达**
  - **涉及文件**：
    - `Shared/Models/KIWIModels.swift`、`Shared/Models/KIWIStore.swift`、`KIWI/KIWIApp.swift`
    - `KIWIWidgets/KIWIWidgetIntents.swift`、`KIWIWidgets/KIWIWidgetBundle.swift`
    - `KIWI/Views/FolderBuilderView.swift`、`KIWI/Views/WidgetGalleryView.swift`、`KIWI/Views/StyleStudioView.swift`、`KIWI/Views/QuotaConfigView.swift`、`KIWI/Views/CountdownAndToolsView.swift`
    - `Shared/WidgetViews/KIWIModuleViews.swift`
  - **已落地项**：
    1. **彻底修复 UI 变形超出屏幕**：为 `FolderBuilderView`、`StyleStudioView`、`QuotaConfigView`、`CountdownAndToolsView` 的 `ScrollView` 内层 `VStack` 锁定 `.frame(width: contentWidth)`，单列模式卡片锁定 `singleColW = max(240, contentWidth - 32)`，修正大文件夹预览内宽计算与行内 `minWidth: 0, maxWidth: .infinity` 及小组件标签 `maxWidth: maxBoxByW`；
    2. **隐藏 iOS 27 以下设置与流程**：在 iOS 27+ 下隐藏 `FolderBuilderView` 中的「优先使用 Universal Links (iOS 18.1+)」开关、`UL 免中转` / `Scheme 直连` 协议标签、应用编辑页的 URL Scheme / UL / AASA 验证 / 旧快捷指令创建流程，以及 `StyleStudioView` 中 iOS 18 时钟快捷指令桥接配置；
    3. **应用内文件夹实时同步展示 `RunSystemShortcutIntent` 应用**：在 App Group 共享容器新增独立原子文件 `kiwi_synced_shortcuts_v1.json`，`KIWITimelineProvider` 刷新大文件夹时同步写入已绑定的 `SyncedSystemShortcutItem` 列表，主应用冷启异步加载 + 前台激活/进页刷新，在 `FolderBuilderView` 预览与列表（带「原生直达」徽章及「自定义图标」导入）和 `WidgetGalleryView` 首页 Duo 展示中实时呈现；
    4. **全量 21 个小组件统一接入 `RunSystemShortcutIntent`（保留各自默认对应应用，支持编辑页修改）**：为时钟/天气/日历/月历/当日历/TODO/磁带机/电量/CPU/点阵文字/倒计时/工作计时/全部 AI 额度与价格行情小组件新增 `launchShortcut: SystemShortcut?` 参数及 `.kiwiWidgetLaunchTrigger`（含内置交互按钮小组件采用底层 `ZStack` 防拦截，确保刷新/播放/勾选按钮 100% 可点）。
