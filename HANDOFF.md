# KIWI 账号切换交接班记录 (`HANDOFF.md`)

- **更新时间**：2026-12-06 21:12 (+08:00)
- **当前所处阶段**：已完成全链路根因诊断、双目标真实构建体检，并生成 `AGENTS.md`、`PLAN.md`、`HANDOFF.md`。**尚未修改任何业务 Swift/Plist 代码**（严格遵守 `AGENTS.md` 第 6 条「复杂功能先规划、确认后再按单个可验证功能点分段实施」）。
- **接班账号直接入口**：用户确认方案后，按 `PLAN.md` 从 **Task 0（可选基线提交） -> Task 1 -> Task 2 -> Task 3 -> Task 4 -> Task 5 -> Task 6** 逐项实施、逐项 `xcodebuild` 验证、逐项勾选 `[x]` 并提醒 `git commit`。

---

## 1. 当前 Git 与构建基线状态
- **最新已提交 Commit (`HEAD`)**：`64de1f3` — `feat(ios): add Duo Desk HUD (flex/tent/book), dot-matrix cassette & focus soundscape, AI pricing market widget, and text-only dot-matrix folder with 35+ app icons`
- **工作区未提交改动**：共有 **23 个已修改文件（`+5381 / -1184` 行）**，为上一个账号会话遗留的未提交工作成果。
- **本轮真实构建体检结果（已验证通过）**：
  - SDK 环境：`Xcode / iPhoneOS27.2.sdk (iOS 27.2)`
  - 执行命令（注：沙盒内 `swift-plugin-server` 宏服务会被拦截 IPC 报 `StateMacro` 错误，因此构建必须开启 `BypassSandbox: true` 并指定 `/tmp/kiwi_dd`）：
    ```bash
    xcodebuild -project KIWI.xcodeproj -scheme KIWI -configuration Debug -sdk iphoneos -derivedDataPath /tmp/kiwi_dd CODE_SIGNING_ALLOWED=NO build
    ```
  - 结果：`KIWIWidgets` 与 `KIWI` 双 Target 均 **`** BUILD SUCCEEDED **`（0 错误、0 警告）**。

---

## 2. 上一班账号刚改了什么（工作区现有 23 个未提交文件盘点）
> **重要提醒**：在未执行 `Task 0` 提交前，**切勿执行 `git checkout -- .` 或 `git reset --hard`**，否则会丢失上一班账号已完成的以下功能：

1. **文件夹与跳转初步改造（本次需继续深度优化的部分）**：
   - `Shared/Models/KIWIModels.swift`：为 `LauncherAppItem` 增加了 `universalLink` 字段与 `builtInUniversalLink(...)` 白名单映射（含 Apple 原生、海外主流应用及飞书/钉钉/知乎专用 AppLink）；增加了 `preferUniversalLinks` 开关。
   - `Shared/Services/RefreshIntent.swift`：新增了 `#if KIWI_WIDGET_EXTENSION` 下的 `KIWILaunchUniversalLinkIntent`。
   - `KIWIWidgets/KIWIWidgetIntents.swift` & `KIWIWidgetBundle.swift`：新增了 `KIWIFolderWidgetEntity`（长按小组件可按真实文件夹名称选择，修复了旧版 Stepper 卡在 6 的问题）。
   - `KIWI/KIWIApp.swift` & `LaunchBackground.colorset`：尝试引入 `KIWILaunchRelayCoordinator`、`hasMountedMainUI` 延迟挂载与 `#F2F2F7` 浅灰背景伪装（**但引入了浅色模式闪白屏、`12ms` 本体冷启动空等及 `240ms` 转场提前露底等新问题**，详见第 3 节）。
2. **其余已完成业务功能（保持不动，谨防误伤）**：
   - `KIWI/Views/MainTabView.swift` & `StyleStudioView.swift`：新增 `KIWIDeviceWallpaperManager`（支持相册/剪贴板导入本机壁纸并预生成 18KB 高斯模糊图）。
   - `Shared/Services/NowPlayingAndSoundService.swift` & `KIWICreativeModuleViews.swift`：第三方音乐平台跳转、点阵磁带机双转轮/频谱柱及内置专注白噪音引擎（含 `Info.plist` 新增 `UIBackgroundModes: audio`）。
   - `Shared/Services/AIPricingMarketService.swift` & `QuotaConfigView.swift`：多币种订阅比价、实时汇率与 X 额度重置快讯更新。

---

## 3. 当前卡在哪里 / 精确定位的 6 大闪屏与启动瓶颈（待按 `PLAN.md` 施工）

1. **【闪白屏根因】`LaunchBackground.colorset` 浅色模式被改成了亮灰白 `#F2F2F7` + `Info.plist` 缺少 `UIUserInterfaceStyle = Dark`**
   - 位置：`KIWI/Assets.xcassets/LaunchBackground.colorset/Contents.json`、`KIWI/KIWIApp.swift:330`（`Color(uiColor: .systemGroupedBackground)`）。
   - 现象：手机在浅色模式下，无论是**直接冷启动打开 KIWI 本体**（深色 `#0A101E` 界面），还是**从文件夹点击打开抖音/B站/微信**，SpringBoard 都会先全屏爆出一帧刺眼的 `#F2F2F7` 白灰屏再突变深色！
   - 解法：见 `PLAN.md` **Task 1**。

2. **【UL 多余进程唤醒 + `1×1` 绕过】Universal Link 仍多绕了一层 `KIWIWidgets` 扩展进程**
   - 位置：`Shared/WidgetViews/KIWIModuleViews.swift:2870`、`KIWIWidgets/KIWIWidgetBundle.swift:1448`。
   - 现象：当前用自定义 `KIWILaunchUniversalLinkIntent` 包装 `OpenURLIntent`，点击时需先冷启动唤醒 `KIWIWidgets` 扩展进程跑 `perform()`（多花 40–90ms XPC）；改为直接传系统级 `OpenURLIntent(universalURL)` 后可实现 **0 进程唤醒**由 SpringBoard 直拉目标 App。且 `1×1` 模式整卡 `.widgetURL` 硬编码了 `kiwi://launch`，会干扰 UL 直跳。
   - 解法：见 `PLAN.md` **Task 2**。

3. **【小号文件夹点击失效 Bug】`.systemSmall`（`2×2` / `1×2`）文件夹中非 UL 图标使用 `Link` 导致点击落入编辑页**
   - 位置：`Shared/WidgetViews/KIWIModuleViews.swift:2875`。
   - 现象：WidgetKit 在 `.systemSmall` 上忽略多区域 `Link(destination:)`，导致小号 `2×2` / `1×2` 文件夹点微信/支付宝全部触发 `.widgetURL(kiwi://open?tab=folders)` 跳进了 KIWI 文件夹编辑页！此外 `RefreshIntent.swift:435` 的 `openAppWhenRun` 在 iOS 26/27 SDK 已标记弃用（新接口为 `supportedModes: IntentModes`）。
   - 解法：见 `PLAN.md` **Task 3**（新增跨双 Target 的 `KIWILaunchAppRelayIntent` 承载小尺寸独立热区与极速前台直拉）。

4. **【热启动二次闪屏】`KIWIApp.swift:295` 在 `240ms` 提前解除遮罩并挂载主界面**
   - 位置：`KIWI/KIWIApp.swift:285-296`。
   - 现象：`UIApplication.shared.open` 回调 `success` 后仅过 `240ms`/`320ms` 就把 `isRelaying` 置回 `false` 并 `mountMainUIImmediate()`，此时 SpringBoard 跨 App 转场动画（约 400ms）尚未结束，导致转场末尾闪出一帧 KIWI 主界面！
   - 解法：见 `PLAN.md` **Task 4**（严格等到 `scenePhase == .background` 目标应用完全盖住 KIWI 后，才退遮罩并挂载主界面快照）。

5. **【KIWI 本体冷启动慢 & 首帧跳变】无条件 `12ms` 睡眠 + 5 个 Tab 同时构建 `NavigationStack` 与全屏壁纸 + 冷启动无条件重载文件夹组件**
   - 位置：`KIWI/KIWIApp.swift:415-420`、`KIWI/KIWIApp.swift:542`、`KIWI/Views/MainTabView.swift:155-229`。
   - 现象：用户正常点开 KIWI 本体也得先空等一帧（`Task.yield` + `12ms`），随后一次性创建全部 5 个 Tab 的导航栈与壁纸，并在 `650ms` 无条件调用 `reloadTimelines(ofKind: "KIWILargeFolderWidget")`。
   - 解法：见 `PLAN.md` **Task 5**（通过只读 `UIApplicationDelegate` 检查 `connectionOptions.urlContexts` 区分正常启动与中转启动——**绝不替换 `UISceneDelegate`**；正常启动第 0 帧直挂主界面，中转启动第 0 帧零开销拦截；未访问 Tab 惰性化内部壁纸宿主）。

6. **【文件夹渲染与写盘冗余】`11×11` 手绘点阵无缓存、`.localOnly` Timeline 被遥测采样阻塞 120ms+、`UserDefaults.standard` 重复写整包图标 JSON**
   - 位置：`Shared/WidgetViews/KIWIModuleViews.swift:3449`、`KIWIWidgets/KIWIWidgetBundle.swift:169-183`、`Shared/Models/KIWIStore.swift:663`。
   - 解法：见 `PLAN.md` **Task 6**。

---

## 4. 哪些细节绝对不能动（高压线）
1. **绝不能替换 `UISceneDelegate`**：在 Task 5 使用 `@UIApplicationDelegateAdaptor` 时，只允许读取 `options.urlContexts` 后原样返回默认 `UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)`，**严禁**设置自定义 `delegateClass`，否则会破坏 SwiftUI `WindowGroup` 与 iOS 27 Liquid Glass 导航栏/竖向侧栏生命周期！
2. **绝不能给微信、支付宝、小红书、抖音、淘宝、B站等加 Universal Link**：它们的 AASA 排除了根路径，加了必跳 Safari 浏览器。
3. **绝不能运行 `xcodegen` 覆盖 `KIWI.xcodeproj/project.pbxproj`**：真机 Bundle ID（`com.eat5kiwis.app`）与 Debug Entitlements 都在现有 `pbxproj` 中。
4. **绝不能在 `KIWIWidgets` 扩展代码路径无宏保护地引用 `UIApplication.shared`**：共享文件（如 `RefreshIntent.swift`）中凡涉及宿主跳转代码必须包裹在 `#if !KIWI_WIDGET_EXTENSION && canImport(UIKit)` 内。

---

## 5. 下一个账号接手后的三步操作指南
1. 先阅读本文件与 `PLAN.md`，确认用户是否同意先执行 **Task 0**（将当前 23 个已编译通过的未提交文件做一次基线 `git commit`）。
2. 严格按 `PLAN.md` 中 **Task 1 -> Task 6** 的顺序，每次只改 1 个原子任务涉及的文件，改完立即运行：
   ```bash
   xcodebuild -project KIWI.xcodeproj -scheme KIWI -configuration Debug -sdk iphoneos -derivedDataPath /tmp/kiwi_dd CODE_SIGNING_ALLOWED=NO build
   ```
   确认双目标 0 错误 0 警告后，勾选 `PLAN.md` 对应 `[x]`，贴出真实构建输出并提醒/执行阶段性 `git commit`。
3. 准备切号前，将最新进度、最新 `HEAD` commit 号与待真机验证项更新回本 `HANDOFF.md`。
