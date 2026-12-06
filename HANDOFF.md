# KIWI 账号切换交接班记录 (`HANDOFF.md`)

- **更新时间**：2026-12-06 22:47 (+08:00)
- **当前所处阶段**：已完成 `PLAN.md` 全部优化任务（Task 0 ~ Task 6）以及真机首轮实测反馈闭环修复（Task 7 & Task 8：修复 Instagram 等支持 Universal Link 应用免唤醒直跳 + 彻底消除中转“先蓝屏再跳转”与 400ms 卡顿），双 Target 零错误零警告编译通过并已归档提交。
- **接班账号直接入口**：当前工作区干净，可直接真机安装复测“支持 UL 应用直接跳转、不支持 UL 应用纯黑极速中转跳转”及 KIWI 本体冷热启动表现。

---

## 1. 真机反馈根因与本轮闭环修复记录

### 问题 A：“ins这些都启动不了了”（支持 Universal Link 的应用点击无响应）
- **确切根因**：
  1. 此前 `937f8a9` 将 `Button(intent: KIWILaunchUniversalLinkIntent(...))` 改为了直接传系统 `Button(intent: OpenURLIntent(universalURL))`——在 WidgetKit 中，直接绑在 `Button` 上的 `OpenURLIntent` 仅允许打开宿主自身 Associated Domains 下的链接，外部三方域名（如 `instagram.com`、`youtube.com`、`x.com`、`applink.feishu.cn`）会被系统静默丢弃；
  2. 原 `KIWILaunchUniversalLinkIntent` 被 `#if KIWI_WIDGET_EXTENSION` 隔离，未注册进主应用 `KIWI.app/Metadata.appintents`，且被误加了 `supportedModes = [.background]` 抑制了前台打开意图传递。
- **已落地修复**：
  - 恢复完整 38+ 款支持根路径 AASA 的 `builtInUniversalLink` 白名单与 `preferUniversalLinks = true` 默认策略（**支持则免唤醒直跳，不支持则走中转**）；
  - 移除 `RefreshIntent.swift` 中 `KIWILaunchUniversalLinkIntent` 的 `#if KIWI_WIDGET_EXTENSION` 与 `[.background]` 限制，使双 Target 同步注册元数据，保持 `openAppWhenRun = false`（不唤醒 KIWI）并在扩展内返回 `.result(opensIntent: OpenURLIntent(url))` 直接拉起目标应用。

### 问题 B：“跳转也是先蓝屏再跳转”（不支持 UL 的应用中转时先停留在蓝屏再跳走）
- **确切根因（三重叠加）**：
  1. **颜色偏蓝**：`LaunchBackground.colorset` 与 `KIWIRelayCamouflagePlaceholderView` 此前设为 `#060A14`（`RGB(6, 10, 20)`），在 iPhone OLED 屏幕上蓝色子像素发光，肉眼呈现明显深蓝屏；
  2. **冷启动过早 `open` 导致 400ms 罚站**：`KIWIHostLaunchAppDelegate.configurationForConnecting` 在 `UIScene` 尚未连接挂载前就调用了 `interceptIfNeeded`，导致 `UIApplication.shared.open` 因无前台场景直接失败，同时写入了 `lastHandledKey` 把 20ms 后真正可跳转的 `.onOpenURL` 当成重复请求拦截丢弃，迫使 App 停留在蓝屏等满 400ms 缩放动画到 `scenePhase == .active` 才触发重试；
  3. **热启动蓝壁纸快照**：中转退入 `.background` 时调用了 `mountMainUIImmediate()`，把默认“极光丝绸”亮蓝色光学壁纸的 `MainTabView` 存成了 SpringBoard 后台场景快照，导致第 2 次起热启动中转先放大蓝色主界面快照。
- **已落地修复**：
  - `LaunchBackground.colorset`、`UIWindow.backgroundColor` 与 `KIWIRelayCamouflagePlaceholderView` 统一改为 **`#000000` 纯黑**（OLED 像素物理关闭，零蓝光；若用户开启了同步本机壁纸则显示对应高斯模糊壁纸）；
  - `configurationForConnecting` 改为只调 `prepareColdRelayBackdrop()`（仅置纯黑遮罩，不提前调 `open`、不写 `lastHandledKey`），让 `.onOpenURL` 在场景刚连接瞬间第 1 行直接发出 `UIApplication.shared.open`，并新增 `35ms` 挂载期极速重试；
  - 中转进入 `.background` 时保持 `#000000` 纯黑快照（不预挂载蓝色 `MainTabView`）；当用户直接点桌面 KIWI 图标或从多任务切回 KIWI（`scenePhase == .active` 且无新中转 URL）时，20ms 内自动解除遮罩并挂载完整 `MainTabView`。

---

## 2. 当前构建状态（已真实编译验证）
- **验证命令**：
  ```bash
  xcodebuild -project KIWI.xcodeproj -scheme KIWI -configuration Debug -sdk iphoneos -derivedDataPath /tmp/kiwi_dd CODE_SIGNING_ALLOWED=NO build
  ```
- **结果**：`KIWIWidgets` 与 `KIWI` 双目标 **`** BUILD SUCCEEDED **`（0 warnings, 0 errors）**。

---

## 3. 哪些细节绝对不能动（高压防回归线）
1. **严禁在小组件 `Button(intent:)` 直接传 `OpenURLIntent(externalURL)`**，也**严禁给 `KIWILaunchUniversalLinkIntent` 加 `#if KIWI_WIDGET_EXTENSION` 或 `supportedModes = [.background]`**（会导致 Instagram 等 UL 应用再次点击无响应）。
2. **严禁将 `LaunchBackground.colorset` 或中转遮罩改回非纯黑的深蓝/亮灰色**，也**严禁在中转 `.background` 回调中预挂载 `MainTabView`**（会导致热启动中转再次闪蓝屏）。
3. **严禁在 `KIWIHostLaunchAppDelegate.configurationForConnecting` 中直接调用 `interceptIfNeeded` / `UIApplication.shared.open`**，也**严禁设置自定义 `UISceneConfiguration.delegateClass`**。
4. **严禁给微信、支付宝、小红书、抖音、淘宝、B站、美团、网易云、QQ音乐强加内置 Universal Link**（它们的 AASA 排除了根路径，加了会跳进 Safari 网页）。
