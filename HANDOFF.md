# KIWI 账号切换交接班记录 (`HANDOFF.md`)

- **更新时间**：2026-12-06 22:13 (+08:00)
- **当前所处阶段**：`PLAN.md` 中 **Task 0 ~ Task 6 已全部实施完毕**，每一步均通过 `KIWI` + `KIWIWidgets` 双 Target 零错误、零警告真实 `xcodebuild` 验证并独立 `git commit`，工作区干净。
- **接班账号直接入口**：当前代码已处于随时可安装真机验收或开启下一项新功能的状态；若真机实测有细节微调反馈，请结合控制台日志与下方第 4 节防回归红线最小化调整。

---

## 1. 本班次刚完成的全部提交记录（可按单步独立回滚）
| Commit | 对应任务 | 核心改动摘要 |
| :--- | :--- | :--- |
| `0e0d8af` | **Task 0** | 归档工作区既有 23 个已验证修改文件并建立 `AGENTS.md` / `PLAN.md` / `HANDOFF.md` 基线 |
| `5678deb` | **Task 1** | `KIWI/Info.plist` 增加 `UIUserInterfaceStyle = Dark`，统一 `LaunchBackground.colorset`、`UIWindow` 与中转遮罩为 `#060A14` 黑曜底色，消除浅色模式闪白屏 |
| `937f8a9` | **Task 2** | 文件夹支持 Universal Links 的应用升级为系统级 `Button(intent: OpenURLIntent(universalURL))`（0 宿主唤醒 + 0 扩展唤醒），修复 `1×1` `.widgetURL` 绕过 UL 问题 |
| `d9d609e` | **Task 3** | 新增跨双 Target 的 `KIWILaunchAppRelayIntent`（兼容 iOS 18 `openAppWhenRun` 与 iOS 26+ `supportedModes = [.foreground(.immediate)]`），修复 `.systemSmall`（`2×2` / `1×2`）文件夹非 UL 图标点击跳编辑页问题 |
| `f0b2e4a` | **Task 4** | 重构 `KIWILaunchRelayCoordinator`：移除 `240ms` 提前挂载定时器并修复 `.active` 0.32s 竞态，严格保持遮罩至 `scenePhase == .background`（目标 App 完全覆盖后）再解除并挂载主界面快照，支持首次打开系统弹窗挂起等待 |
| `ed9f081` | **Task 5** | 新增只读 `KIWIHostLaunchAppDelegate`（不替换 `UISceneDelegate`）：正常点开 KIWI 本体第 0 帧直接挂载 `MainTabView`（零 12ms 空等），冷启动 `kiwi://launch` 连接阶段即刻直发跳转；未访问 Tab 惰性化内部壁纸与几何容器；移除冷启动无条件重载文件夹小组件 |
| `87309a2` | **Task 6** | 为 `DotMatrixFolderSymbolGlyph` 增加 `NSLock` 静态 `11×11` 权重缓存；解除 `.localOnly` 小组件 Timeline 刷新的双点 CPU 采样阻塞；App Group JSON 写盘成功时不再重复写入 `UserDefaults.standard` 并后台清理历史超大图标键 |

---

## 2. 当前构建状态（已真实编译验证）
- **SDK 环境**：`Xcode / iPhoneOS27.2.sdk (iOS 27.2)`
- **验证命令**（沙盒内 `swift-plugin-server` 宏插件 IPC 受限，须带 `BypassSandbox: true`）：
  ```bash
  xcodebuild -project KIWI.xcodeproj -scheme KIWI -configuration Debug -sdk iphoneos -derivedDataPath /tmp/kiwi_dd CODE_SIGNING_ALLOWED=NO build
  ```
- **编译结果**：`KIWIWidgets` 与 `KIWI` 双目标 **`** BUILD SUCCEEDED **`（0 warnings, 0 errors）**。

---

## 3. 待真机确认项（编译无法替代真机视觉验收）
1. **浅色系统模式无白闪**：将手机调至系统「浅色模式」，测试杀后台冷启动 KIWI 本体、以及从文件夹点击微信/抖音/小红书，确认全程黑曜平滑过渡（或显示已同步模糊壁纸），无亮灰白闪屏。
2. **Universal Links 零唤醒直达**：点击文件夹内的飞书、钉钉、知乎、Apple Music、地图、App Store、YouTube、ChatGPT、Telegram 等应用，确认秒开且后台多任务不新起 KIWI 卡片。
3. **小号（Small）`2×2` / `1×2` 文件夹逐图标直达**：在桌面添加小号透明大文件夹并配置微信、支付宝、相机、设置等非 UL 应用，确认点击任一图标均准确拉起对应应用。
4. **连续热启动中转无二次闪屏 & 本体回切正常**：连续 3–5 次从桌面文件夹点击不同 Scheme 应用（确认转场尾部不闪出 KIWI 主界面），随后直接点击桌面 KIWI 图标或从后台多任务切回 KIWI，确认主界面 100% 正常交互且 iPhone Duo 右侧竖向侧栏正常。

---

## 4. 哪些细节绝对不能动（防回归高压线）
1. **绝不能在 `KIWIHostLaunchAppDelegate` 中设置自定义 `UISceneConfiguration.delegateClass`**：一旦替换 SwiftUI 原生 `AppSceneDelegate`，会破坏 `WindowGroup` 与 iOS 27 Liquid Glass 导航栏及右侧竖向侧栏生命周期。
2. **绝不能在跨应用转场完成前（`scenePhase != .background`）提前将 `isRelaying` 置回 `false`**：否则必现转场尾部闪出 `MainTabView` 的二次闪屏。
3. **绝不能给微信、支付宝、小红书、抖音、淘宝、B站、美团、网易云、QQ音乐强加内置 Universal Link**：这些国内应用的 H5 根路径被 AASA 排除，填入 UL 会导致跳 Safari 网页而非打开 App。
4. **绝不能直接运行 `xcodegen generate` 覆盖 `KIWI.xcodeproj/project.pbxproj`**：真机签名 `com.eat5kiwis.app` 与 Debug Entitlements 均维护在现有 `pbxproj` 中。
5. **绝不能删除 `RefreshIntent.swift` 中的 `KIWILaunchUniversalLinkIntent` 兼容结构**：用户桌面可能驻留更新前已序列化的旧小组件快照，保留该结构体可确保平滑过渡不失效。
