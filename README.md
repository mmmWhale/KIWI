# DuoMatrix · iPhone Duo 点阵与液态玻璃桌面美化组件套件

专为 **iPhone Duo（5.4" 外屏 + 7.6" 展开态折叠内屏，iOS 26/27）** 打造的桌面美化与 AI 额度监控小组件应用。融合 **vTimer 经典 5×7 LED 点阵数字/时间矩阵美学** 与 **Apple Liquid Glass（液态玻璃）高折射透明材质**。

---

## ✨ 核心特性

1. **vTimer 风格 5×7 LED 点阵数字与矩阵引擎**
   - 原生 SwiftUI `Canvas`（`DotMatrixGlyphs.swift`）与 Web 高清矢量 SVG（`dot-matrix.js`）双端同源字模。
   - 支持发光灯珠余辉（Phosphor Glow）、未点亮暗格矩阵（Ghost Matrix Dots）、圆形灯珠 / 方形像素一键切换，内置 **vTimer 琥珀橙、极客荧光绿、冰川纯白、赛博电光青、流光紫罗兰、绯红脉冲** 6 套主题。
2. **iOS 26 / 27 Liquid Glass 透明折射材质**
   - 原生端基于 `.glassEffect(.regular, in:)`、高光折射描边（Specular Rim `AngularGradient`）及 `widgetRenderingMode` 锁屏/待机自适应降级。
   - 预览端支持实时调节磨砂度（Frost Blur）、边缘折射率（Specular Rim）、底色浓度与鼠标动态高光追踪。
3. **AI 平台额度使用状态矩阵（核心主打组件）**
   - 内置 **Claude（Max 5h 滑动窗口配额 + 秒级重置倒计时）、OpenAI、Google Gemini、DeepSeek、Cursor（月度 Fast Requests）、OpenRouter** 及自定义网关监控。
   - 支持 iOS Keychain 安全保存 API Key、AppGroup 跨进程共享数据，以及桌面小组件右上角 **AppIntent 免开应用一键同步余额**。
   - 低额度自动多级变色预警（`<30%` 明黄预警、`<12%` 绯红告警）。
4. **五大桌面美化与效率扩展小组件**
   - **vTimer 倒计时 & 时间流逝点阵**：支持目标日倒计时及年度（365天）/ 月度（30天）/ 今日（24h）点阵可视化。
   - **点阵液态玻璃日历**：大号点阵日期、当月矩阵日历、今日高亮胶囊与近期日程卡片。
   - **A20 Pro CPU / 统一内存实时监控**：原生端通过 Mach 内核 `host_processor_info` 与 `vm_statistics64` 采集核心负载、16GB 统一内存压力与机身热状态。
   - **点阵液态玻璃天气**：大号点阵气温、多城市空气质量（AQI）与逐小时天气胶囊。
   - **透明液态玻璃大文件夹**：支持 `3×3` 图标网格 + 右下角经典 `2×2` 嵌套子文件夹展开、点阵未读角标及 URL Scheme 一键唤起应用。
5. **iPhone Duo 内外双屏全姿态适配**
   - **7.6" 展开态内屏（1878 × 2670）**：支持 `4×2` / `systemExtraLarge` 超宽 6 平台 AI 指挥中心、四列桌面网格及主应用 `NavigationSplitView` 双栏实时预览台。
   - **5.4" 折叠态外屏（1398 × 2034）& 全天候锁屏**：紧凑双列桌面布局与锁屏点阵时钟 + 4 枚液态玻璃锁屏复杂功能小组件。

---

## 📂 目录结构

```text
KIWI2/
├── ios/                                      # 原生 iOS 26/27 SwiftUI + WidgetKit 完整源码
│   ├── project.yml                           # XcodeGen 工程配置文件
│   ├── Package.swift                         # Shared 核心模块 Swift Package 定义
│   ├── Shared/                               # 主应用与 Widget 共享层 (DesignSystem / Models / Services)
│   ├── DuoMatrixApp/                         # iPhone Duo 双屏自适应主应用
│   └── DuoMatrixWidgets/                     # 6 款桌面与锁屏 WidgetKit 扩展 + AppIntents
└── preview/                                  # Windows / 浏览器端高保真 iPhone Duo 双屏交互模拟器
    ├── server.mjs                            # 零依赖本地预览服务 + 可选 API 余额免跨域查询代理
    ├── index.html                            # 模拟器工作台主入口
    ├── styles/                               # 钛金属折叠机身、Liquid Glass 光学折射与组件样式
    └── js/                                   # 5x7 点阵引擎、实时状态中心与全组件交互逻辑
```

---

## 🚀 快速运行指南

### 1. 在当前 Windows / 浏览器直接交互体验双屏模拟器

```powershell
node preview/server.mjs
```

随后在浏览器访问 `http://127.0.0.1:3456` 即可切换 **7.6" 展开内屏 / 5.4" 折叠外屏 / 外屏锁屏 / 主应用配置台**、进入 **编辑桌面（Jiggle Mode）** 以及实时调校点阵色彩与 Liquid Glass 参数。

### 2. 在 macOS + Xcode 编译原生 iOS 应用与小组件

1. 安装 [XcodeGen](https://github.com/yonaskolb/XcodeGen)（`brew install xcodegen`）并进入 `ios/` 目录：
   ```bash
   cd ios
   xcodegen generate
   open DuoMatrix.xcodeproj
   ```
2. 在 Xcode 的 **Signing & Capabilities** 中配置您的 Apple Developer Team，并确保 `DuoMatrix` 与 `DuoMatrixWidgets` 均勾选 App Group：`group.com.kiwi.duomatrix.shared`。
3. 选择 **iPhone Duo (iOS 27 Simulator)** 或真机即可编译运行并在主屏幕/锁屏添加全部 6 款小组件。
