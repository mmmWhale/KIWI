# DuoMatrix — iPhone Duo 点阵 AI 额度 & 时间可视化小组件

参考 **vTimer** 的时间流逝点阵美学，专为 **iPhone Duo (iOS 27.1 SDK)** 内外双屏打造的点阵数字小组件应用，核心聚焦 **OpenAI Codex / Google Gemini / Anthropic Claude** 的 **5 小时滚动窗口 (5h)** 与 **每周额度 (Weekly)** 监控，并融合今日/本周时间流逝与重置倒计时点阵显示。

## 核心特性

1. **专为 iPhone Duo (iOS 27.1+) 原生适配**
   - **双屏无黑边满屏渲染**：针对 Xcode 27.1 (`sdk 27.1`) 构建，自动填满 5.4" 外屏 (`466 × 678 pt`) 与 7.6" 折叠内屏 (`951 × 669 pt`)。
   - **右侧 84pt 垂直控制栏适配**：所有 `TabView` 与 `ToolbarItem` 均采用 `Label(title, systemImage:)` 规范并配置 `.toolbarVerticalCompressionBehavior(.prefersTabBar)`，完美融入 iPhone Duo 右侧系统状态/工具纵栏。
   - **折痕感知布局 (`ArrangementView` & `ReservedRegion`)**：主界面与组件工坊基于 `ArrangementView` 在外屏单栏堆叠、内屏双栏平铺；在 **Book 半折姿态** 下自动绕开中央 `40pt` `ReservedRegion.Kind.division` 折痕区域。`systemExtraLarge` 超大桌面组件同样采用左右对称双栏中缝设计。
   - **铰链交互 (`onHingeChange`)**：实时监听 `DeviceHinge` 展开角度与姿态 (`closed` / `partiallyOpen` / `fullyOpen`)。

2. **高精度 5×7 硬件点阵数字引擎 (`DotMatrixFont` & `Canvas`)**
   - 自研 `5×7` 位图字模 + SwiftUI `Canvas` 矢量渲染，支持未点亮暗格底点（Ghost Matrix Dots）。
   - **3 种像素颗粒形态**：Nothing/博朗圆点阵 (`nothingCircle`)、复古 LED 方格像素 (`retroSquare`)、仪表盘胶囊点阵 (`capsuleLED`)。
   - **5 套主题配色**：Nothing 赤红黑底、博朗琥珀荧光、Codex 终端翠绿、Gemini 星云冰蓝、极简白昼墨点。

3. **App 内置登录态 / Token 直连各平台额度接口**
   - **Codex**: 直连 `GET https://chatgpt.com/backend-api/wham/usage`（支持内置 `WKWebView` 提取会话换取 `accessToken`，或填入 OAuth Bearer + Refresh Token 自动续期），动态识别 `18000s (5h)` 与 `604800s (7d)` 窗口及重置券数量。
   - **Gemini**: 支持内置 `WKWebView` 登录态直连 `gemini.google.com/usage` GraphQL (`GXU_FIVE_HOURLY` / `GXU_WEEKLY` 池)，同时支持 Gemini CLI / Code Assist OAuth (`retrieveUserQuota`)。
   - **Claude**: 支持 OAuth (`api.anthropic.com/api/oauth/usage` 的 `five_hour` / `seven_day`) 与内置网页 `sessionKey` (`claude.ai/api/organizations/{orgId}/usage`)。
   - **vTimer 速率与时间感知融合**：小组件同时渲染 5h 窗口时间流逝游标（Pace Marker）与今日 48 半小时时间点阵，一眼判断消耗速度是否超前于时间流逝。

## 在 Xcode 27.1 中打开与运行

```bash
# 1. 使用 XcodeGen 生成 Xcode 工程
brew install xcodegen
cd DuoMatrix
xcodegen generate

# 2. 使用 Xcode 27.1+ 打开并选择 iPhone Duo 模拟器
open DuoMatrix.xcodeproj
```

> **提示**：请在 Signing & Capabilities 中将 `DuoMatrixApp` 与 `DuoMatrixWidgets` 的 Team 替换为你的开发者账号，并确保开启 App Groups (`group.com.duomatrix.vtimer`) 与 Keychain Sharing。必须使用 **Xcode 27.1 或更高版本** 编译，以写入 `LC_BUILD_VERSION sdk 27.1` 解锁 iPhone Duo 全屏纵栏与折痕 API。
