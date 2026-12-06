# KIWI iOS / SwiftUI / WidgetKit 工程行为准则 (`AGENTS.md`)

> 本文件为跨账号协作最高准则（Antigravity 自动加载）。任何账号在修改代码前必须完整遵守以下不变量、红线与协作流程。架构变化时同步更新本文件。

---

## 1. 核心视觉与架构不变量（严禁拆东墙补西墙）
修改任何 UI、布局或小组件渲染逻辑前，必须先核对以下不变量，禁止为满足局部需求破坏已有约束：
- **iPhone Duo 真实机型比例锁定**：闭合外屏固定基准 `362 × 524`，展开双屏固定基准 `740 × 524`，90° 悬停固定基准 `548 × 516`；一律使用统一等比缩放，**禁止**动态拉伸或压扁 `canonH` 凑满视口。
- **对齐与安全区**：展开双屏下 `KIWI` 标题、顶部选项栏与 Duo 模型左侧须保持视觉一线对齐；闭合外屏不得出现圆角裁切标题；页面主标题与导航栏操作项须兼容 iOS 27 竖向侧栏（Vertical Bar）。
- **WidgetKit Clear / Tinted 渲染一致性**：非白色点阵与同步文案在透明/色调模式下通过 `KIWIWidgetBitmapRenderer` + `.widgetAccentedRenderingMode(.fullColor)` 渲染时，必须保持原生字号 1:1 比例，禁止无约束 `.resizable().aspectRatio(.fit)` 导致文本异常缩小。
- **跨进程共享持久化**：`KIWI` 与 `KIWIWidgets` 之间的数据持久化使用 `KIWIStore.sharedContainerURL` 下的原子 JSON 文件（`kiwi_dashboard_snapshot_v2.json`），App Group ID 与容器 URL 每进程仅解析并缓存一次；禁止在常规读写路径调用 `UserDefaults(suiteName:)` 触发 `CFPrefsPlistSource ... detaching from cfprefsd`。

---

## 2. SwiftUI / iOS 27 稳定性红线（绝对禁止）
- **禁止 `.drawingGroup()` 包裹重型/UIKit 视图树**：严禁对包含 `ScrollView`、`List`、`.refreshable`、`LazyVStack/LazyVGrid`、`TextField`、`TimelineView` 或大量 `Canvas` 的容器添加 `.drawingGroup()`，也禁止为实现折叠/切换动画复制整棵设备或组件视图树。
- **禁止 `ToolbarItem` 几何反馈循环**：严禁在 `ToolbarItem` 内通过 `.onGeometryChange` / `GeometryReader` 反向修改 `@State` 去驱动同一 `ToolbarItem` 的 `padding` 或 `frame`（在 iOS 27 液态玻璃导航栏易触发 `UINavigationBar` / `AttributeGraph` 布局递归或启动崩溃）。
- **禁止 `ToolbarItem` 内切换视图身份**：刷新按钮等控件不得用 `if/else` 在 `ProgressView()` 与 `Image` 之间切换（iOS 27 Liquid Glass 会渲染出异常大圆点），须保持单一稳定 SF Symbol 身份并配合 `.symbolEffect`。
- **禁止冷启动主线程同步阻塞**：`KIWIStore.init()` 及 `@MainActor` 启动首帧路径中，严禁同步执行 Keychain 批量迁移（`SecItem*` 循环）、`UserDefaults.dictionaryRepresentation()` 或大文件写盘；此类任务必须异步放入后台队列并做好锁去重。
- **禁止在 `View` 的 `@State` 默认值中直接读取全局 `@MainActor` 单例**：应由父视图显式传参，或在安全生命周期内同步。
- **控制 `Canvas` 离屏阴影开销**：同一屏幕存在多个点阵 `Canvas` 时，单次绘制最多使用 1 层 `context.drawLayer(.shadow)` 宽辉光，其余光晕优先用零离屏缓冲的描边/填充实现。

---

## 3. 目录分工与双 Target 编译边界
本工程包含两个编译目标：**`KIWI`**（宿主主应用）与 **`KIWIWidgets`**（WidgetKit 扩展，定义了编译条件 `KIWI_WIDGET_EXTENSION`）。

| 目录 / 文件 | Target 归属 | 核心职责与边界约束 |
| :--- | :--- | :--- |
| `KIWI/KIWIApp.swift` | 仅 `KIWI` | 应用入口、`KIWILaunchRelayCoordinator` 极速中转状态机、前后台生命周期与定时同步调度 |
| `KIWI/Views/*` | 仅 `KIWI` | 主应用 5 大 Tab 页面（`MainTabView`、`WidgetGalleryView`、`FolderBuilderView`、`QuotaConfigView`、`StyleStudioView`、`CountdownAndToolsView`）及 `DuoDeskHUDView`、`KIWIDeviceWallpaperManager` |
| `KIWI/Services/LocalAppDiscoveryService.swift` | 仅 `KIWI` | 本机 `canOpenURL` 扫描（严守 Info.plist 50 个三方 Scheme 上限）、iTunes 软件库搜索、图标 96×96 压缩 |
| `KIWIWidgets/KIWIWidgetBundle.swift` | 仅 `KIWIWidgets` | 全部桌面与锁屏小组件注册、`KIWITimelineProvider` 按 `WidgetRefreshScope` 分域刷新策略 |
| `KIWIWidgets/KIWIWidgetIntents.swift` | 仅 `KIWIWidgets` | 小组件长按编辑 `WidgetConfigurationIntent` 与动态 `KIWIFolderWidgetEntity`（按真实文件夹名选择） |
| `Shared/Models/*` | 双 Target 共享 | `KIWIModels.swift`（数据模型、预设应用库、Universal Links 映射）、`KIWITheme.swift`、`KIWIStore.swift`（App Group 原子持久化与字段级合并） |
| `Shared/DesignSystem/*` | 双 Target 共享 | `DotMatrixRenderer.swift`（5×7 / 11×11 / 13×13 点阵与 `KIWIWidgetBitmapRenderer`）、`StyleContainers.swift`、`ProgressAndRings.swift` |
| `Shared/WidgetViews/*` | 双 Target 共享 | `KIWIModuleViews.swift`（含 `LargeFolderContentView` 等核心小组件视图）、`KIWICreativeModuleViews.swift`（磁带机与 AI 行情视图）；主应用预览与桌面小组件 100% 复用同一套视图 |
| `Shared/Services/*` | 双 Target 共享 | 跨进程 `AppIntent`（`RefreshIntent.swift`）、额度/天气/日历/音乐/遥测/Keychain 服务。**凡调用 `UIApplication.shared` 或扩展禁用 API 必须用 `#if !KIWI_WIDGET_EXTENSION` 严格隔离** |
| `Scripts/*` | 外部辅助脚本 | `kiwi_quota_bridge.py`（电脑端额度桥接与 Gist 同步）、`cloudflare_worker_relay.js`、`sync_to_github.py` |

---

## 4. 严禁触碰的旧逻辑与历史兼容原因（防回归铁律）
1. **严禁直接运行 `xcodegen generate` 覆盖 `KIWI.xcodeproj`**：
   - **原因**：`project.yml` 中的 `com.kiwi.app` 仅为早期模板，真实 `KIWI.xcodeproj/project.pbxproj` 已绑定真机开发者签名 `com.eat5kiwis.app` / `com.eat5kiwis.app.widgets`、`group.com.eat5kiwis.app.widgets` 及独立的 `KIWIDebug.entitlements` / `KIWIWidgetsDebug.entitlements`。盲目重生成工程文件会导致真机签名、App Group 与 Keychain 权限全部失效。新增源码文件必须精准同步 `project.pbxproj`（及记录到配置核对清单）。
2. **严禁删除 `KIWIStore` 与 `KeychainVault` 的运行时动态探测逻辑**：
   - **原因**：多开发者账号轮换真机签名时，Bundle ID 前缀与 Entitlements 访问组（如 `eat3kiwis` / `eat5kiwis` / `eatyourkiwis`）可能存在差异。`KIWIStore.ensureAppGroupResolvedLocked()` 与 `KeychainVault` 的运行时 `SecItemCopyMatching` 探针确保跨账号重签后仍能精准命中有效容器，且 `KeychainVault` 删除旧项时严禁去掉 `kSecAttrAccessGroup`（否则无作用域 `SecItemDelete` 会误删共享组内的有效 Token）。
3. **严禁给无根路径 AASA 的国内主流 App 强加内置 Universal Link**：
   - **原因**：`LauncherAppItem.builtInUniversalLink` 仅收录原生 AASA 支持根路径直达的应用（Apple 原生、海外主流及飞书/钉钉/知乎专用 `applink` 域名）。微信、支付宝、小红书、抖音、淘宝、京东、拼多多、B站、美团、网易云、QQ音乐等的 H5 域名在 AASA 中排除了根路径，若填入 Universal Link 会导致桌面点击直接跳进 Safari 网页而非打开 App！此类应用必须走原生 URL Scheme。
4. **严禁破坏 `KIWIStore.applyRuntimeMerge` 的按字段合并保护**：
   - **原因**：后台网络请求（额度、天气、日历、遥测）异步返回期间，用户可能正在修改主题、增删文件夹图标或切换连接模式。严禁在异步回调中用旧 `snapshot` 整包覆盖写盘，必须走 `mergeAndPersistRuntimeData` / `applyRuntimeMerge`，且保留 `todoCompletionOverrides` 防止 EventKit 刷新回退用户刚勾选的待办。
5. **严禁将实时秒数时钟 `Text(anchorMidnight, style: .timer)` 改回 `Text(timerInterval:countsDown:false)`**：
   - **原因**：iOS 18–27 SpringBoard 在桌面超过 1 小时后会对 `timerInterval` 正计时器丢秒或冻结；以当日零点为锚点的 `style: .timer` 是经过真机验证零 CPU 占用且永久逐秒跳动的唯一原生方案。
6. **严禁破坏 `NowPlayingAndSoundService` 的 5 秒跨进程防反转窗口**：
   - **原因**：桌面磁带组件点击 `AudioPlaybackIntent` 刚写盘的 5 秒内，`KIWIWidgets` 独立扩展进程的 `TimelineProvider` 不得用滞后的 `MPMusicPlayerController` 状态反向覆盖 `nowPlaying`，否则会导致播放/暂停按钮状态来回跳变。
7. **严禁将 `MainTabView` 改回自定义底部栏或破坏直属 `NavigationStack` 结构**：
   - **原因**：iOS 27 在 iPhone Duo 上依赖原生 `TabView` + `Tab(...)` 自动生成电量图标下方的系统级 Liquid Glass 右侧竖向侧栏（Vertical Rail），且每个 `Tab` 内直属单个 `NavigationStack` 才能保证顶部安全区与无胶囊大标题正常对齐。
8. **严禁回退大文件夹“iOS 27 `RunSystemShortcutIntent` 优先 → 支持 UL 直跳 → 纯黑极速中转”三通道架构**：
   - **原因**：
     1) **iOS 27 原生零闪通道（`RunSystemShortcutIntent`）**：用户在桌面「编辑小组件」绑定的 `SystemShortcut` 槽位必须排在最高优先级，通过 `Button(intent: RunSystemShortcutIntent(shortcut: shortcut))` 由 SpringBoard 系统级直拉目标应用（微信、小红书、抖音、支付宝等均 100% 零唤醒宿主、零黑屏），且 `1×1` 模式已绑定 `SystemShortcut` 时整卡 `.widgetURL` 必须返回 `nil` 防拦截；由于 `IPHONEOS_DEPLOYMENT_TARGET = 18.0`，`KIWIResolvedWidgetConfig` 须保持类型擦除存储（`KIWIAnyEquatableSendableBox`）避免破坏双 Target 兼容性；
     2) **直跳通道（Universal Links）**：未绑定 `SystemShortcut` 且支持根路径 AASA 的应用，严禁在小组件 `Button(intent:)` 中直接传入系统 `OpenURLIntent(externalURL)`（WidgetKit 会静默丢弃非宿主域名的外部 URL 导致 Instagram 等点击无响应）！必须通过双 Target 共同编译注册的 `KIWILaunchUniversalLinkIntent`（`openAppWhenRun = false`，不加 `[.background]` 限制）在 `perform()` 中返回 `.result(opensIntent: OpenURLIntent(url))`；
     3) **中转底色（纯黑关像素）**：`KIWI/Info.plist` 的 `UIUserInterfaceStyle = Dark`、`LaunchBackground.colorset`、`UIWindow.backgroundColor` 与 `KIWIRelayCamouflagePlaceholderView` 必须锁定为 **`#000000` 纯黑**（严禁设为 `#060A14` 等深海军蓝导致 OLED 屏出现“蓝屏跳转”），且中转退入 `.background` 时严禁预挂载带蓝色光学壁纸的 `MainTabView` 快照；
     4) **冷启动时序**：`KIWIHostLaunchAppDelegate.configurationForConnecting` 仅允许调用 `prepareColdRelayBackdrop()` 预置纯黑遮罩（**严禁在 `UIScene` 未连接前调用 `UIApplication.shared.open` 或写入 `lastHandledKey`**，否则必触发 `open` 失败并锁死 `.onOpenURL` 造成 400ms 卡顿），且**严禁设置自定义 `UISceneConfiguration.delegateClass`**。

---

## 5. 工程纪律与排障原则
- **严禁把“编译通过”当成“功能正常”**：`xcodebuild` 通过仅证明语法与类型正确，不能证明视觉效果、动画或真机运行态正常。交付时必须明确区分“已编译验证”与“需真机确认”的范围。
- **强制真实构建并贴出输出**：修改代码后必须执行真实的 `xcodebuild` 命令验证 `KIWI` 主应用与 `KIWIWidgets` 扩展双目标均零错误、零警告编译通过，并在回复中贴出真实命令输出摘要，严禁仅口头声明完成。
  - *注：当前环境 iOS 27.2 SDK 的 Swift Macro 插件服务（`swift-plugin-server`）在沙盒内会被拦截 IPC，执行 `xcodebuild` 验证时若遇 `StateMacro` 插件报错，请使用 `BypassSandbox: true` 并指定 `-derivedDataPath /tmp/kiwi_dd`：*
    `xcodebuild -project KIWI.xcodeproj -scheme KIWI -configuration Debug -sdk iphoneos -derivedDataPath /tmp/kiwi_dd CODE_SIGNING_ALLOWED=NO build`
- **崩溃/卡死必须先拿证据再动手**：遇到真机启动崩溃、卡死或系统异常，优先向用户索要 Xcode 控制台日志与崩溃线程调用栈，定位确切根因后再实施最小改动，禁止盲猜连续打补丁。
- **基于真源编写，杜绝凭记忆盲写**：调用较新的系统框架 API（iOS 27 / SwiftUI / WidgetKit / AppIntents）或内部接口时，必须先读取仓库内的真实源码、SDK `.swiftinterface` 或用户提供的官方文档片段，严格对齐当前 SDK 与工程定义，禁止凭记忆臆测接口。
- **简单稳健优先**：优先使用原生、低风险、视图身份稳定的实现。如某需求必须使用脆弱 hack（如位图替代原生文本、替换 `UISceneDelegate`、复杂几何测量），必须先说明风险与替代方案并获得用户确认。

---

## 6. 交付红线与多账号接力协作流程
- **禁止敷衍交付**：严禁使用 Mock 数据、空实现、占位函数或未落地的 `TODO` 敷衍交付。
- **禁止削弱校验与吞异常**：严禁为了通过编译或测试而删除、放宽已有断言，或静默吞掉错误与异常（如空 `catch`、`try?` 掩盖关键故障）。
- **新增文件与系统能力核对清单**：每次新增文件或引入/变更系统能力（如 Target Membership、`project.pbxproj`、`project.yml`、`Info.plist`、`Entitlements`、App Group、Keychain、后台刷新/权限配置）时，必须在回复末尾显式列出需要人工核对的工程配置与权限清单。
- **复杂功能先规划、小步高频提交**：涉及跨架构/UI/底层逻辑的复杂需求，必须先输出修改方案、涉及文件列表与验收标准（同步维护 `PLAN.md`），确认后再按“单个可验证功能点”分段实施，保持 diff 最小且可独立回滚；每跑通一个小功能即提醒或执行阶段性 `git commit`。
- **三账号无缝交接规程（`AGENTS.md` + `PLAN.md` + `HANDOFF.md`）**：
  1. **接班必读**：新账号接手会话的第一步必须先读取 `AGENTS.md`、`PLAN.md` 与 `HANDOFF.md`，严禁脱离 `PLAN.md` 另起炉灶重新发明架构。
  2. **按图施工**：严格按照 `PLAN.md` 中未勾选的 `[ ]` 原子任务顺序推进；每完成并通过 `xcodebuild` 验证一个原子任务，立即将其更新为 `[x]`。
  3. **交班必更**：每次阶段性收尾或准备切换账号前，必须更新 `HANDOFF.md`（写清刚改了什么、当前构建状态、卡点/待真机确认项、绝对不能动的细节）。
