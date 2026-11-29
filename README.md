# KIWI · Liquid Glass & 点阵数字 iOS 全能小组件工坊

**KIWI** 是一款专为 iPhone 打造的原生 SwiftUI + WidgetKit 桌面与锁屏小组件应用。融合了 **vTimer 风格 5×7 / 9×9 LED 点阵数字视觉** 与 **iOS Liquid Glass（液态玻璃极透明折射）** 设计语言，并支持一键在 **Liquid Glass 极透明**、**高斯模糊毛玻璃**、**Google Material Design 3 (MD3)** 与 **纯粹点阵风** 之间无缝切换。

---

## 核心特性一览

### 1. 四大 UI 材质风格自由切换（支持全局 & 单个小组件独立覆盖）
- **Liquid Glass 极透明**：超低底色不透明度（支持自定义 1%–45%）+ 菲涅尔色散边缘高光折射 + `.containerBackground` 原生系统透明适配，让 iPhone 壁纸自然透出。
- **高斯模糊毛玻璃 (Frosted Blur)**：Apple 空间感 `.ultraThinMaterial` 高斯柔光散射 + 顶部弥散氛围光斑。
- **Google Material Design 3 (MD3)**：基于种子色生成动态 Tonal Surface 容器、大圆角胶囊卡片与带断点指示器的 MD3 进度轨道。
- **VTimer 纯粹点阵 (Pure Dot-Matrix)**：黑曜点阵网格底纹 + 高对比发光 LED 像素字符与径向点阵圆环。

### 2. 双形态可视化：进度条 (Progress Bar) + 环形 UI (Ring Gauge)
- **分段点阵进度条 / 液态流光管 / MD3 胶囊轨道**
- **径向点阵圆环 / 多层同心圆环 (`KIWIConcentricRings`) / 弧形仪表盘**

### 3. 七大核心桌面与锁屏小组件 (`KIWIWidgets`)
| 小组件名称 | 支持尺寸 | 功能亮点 |
| :--- | :--- | :--- |
| **AI 额度监控 (`KIWIQuotaWidget`)** | 小 / 中 / 大 / 锁屏圆环与矩形 | 支持 **Google Antigravity**、**OpenAI Codex CLI**、**Claude Code**、**Cursor**、**OpenRouter**、**DeepSeek** 剩余额度百分比、同心圆环与 5H 滚动重置倒计时，支持桌面一键交互刷新 |
| **VTimer 点阵倒计时 (`KIWIVTimerWidget`)** | 小 / 中 / 大 | 点阵数字 `DAYS : HRS : MIN` 倒计时 + 年/月/周/日时间感知点阵网格（365 天生命进度矩阵） |
| **系统实时性能 (`KIWISystemWidget`)** | 小 / 中 / 大 / 锁屏圆环 | 基于 Darwin Mach 内核 (`host_processor_info` & `host_statistics64`) 实时读取 iPhone 多核 CPU 负载、活跃/压缩内存、剩余存储、电量与温控状态 |
| **点阵气象站 (`KIWIWeatherWidget`)** | 小 / 中 / 大 | 免 API Key 接入 Open-Meteo 实时天气，含 9×9 点阵天气像素图标、点阵温度、湿度/UV 双环与未来 5 小时预报 |
| **点阵月历与日程 (`KIWICalendarWidget`)** | 小 / 中 / 大 | 点阵大号今日日期、周一优先全月矩阵日历，并集成 `EventKit` 自动同步系统日历近期日程 |
| **透明大文件夹 (`KIWILargeFolderWidget`)** | 小 / 中 / 大 | 支持 `2×2`、`2×4`、`3×3`（9 宫格）、`3×4`（12 宫格）多应用桌面大文件夹，内置 24 款高频应用（微信、支付宝、扫一扫、ChatGPT、Claude、GitHub、快捷指令等）并支持任意自定义 URL Scheme，桌面点击图标直达对应 App |
| **KIWI Bento 全能看板 (`KIWIBentoWidget`)** | 大号 (4×4) | 一张卡片同时集合点阵时钟、实时天气、Codex/Antigravity 额度条、CPU/RAM 双环、倒计时与 4 宫格快捷启动栏 |

---

## 目录结构

```text
KIWI/
├── KIWI.xcodeproj/                 # 原生 Xcode 工程（直接双击打开即可编译运行）
├── project.yml                     # XcodeGen 工程配置文件
├── Shared/                         # 主应用与 WidgetKit 共享核心模块
│   ├── Models/                     # 主题配置、AI 额度、倒计时、硬件监控、天气、大文件夹数据模型与 AppGroup 存储
│   ├── DesignSystem/               # 5x7/9x9 点阵渲染引擎、Liquid Glass/MD3 容器、进度条与圆环组件
│   ├── Services/                   # Mach CPU/RAM 采样、AI 额度同步、Open-Meteo 天气、EventKit 日历服务
│   └── WidgetViews/                # 主应用实时模拟器与桌面 Widget 1:1 共享视图
├── KIWI/                           # iPhone 主应用工坊（桌面壁纸模拟器、风格调校、额度配置、大文件夹编辑器）
├── KIWIWidgets/                    # iOS WidgetKit 桌面与锁屏小组件扩展 + AppIntents 独立配置
├── Scripts/
│   └── kiwi_quota_bridge.py        # 桌面端 Antigravity / Codex CLI 局域网额度同步桥接脚本
└── Preview/
    └── index.html                  # 免编译浏览器交互预览页面（可在 Windows / macOS 直接双击体验 UI）
```

---

## 快速运行指南

### 1. 在 Mac 上使用 Xcode 编译到 iPhone / 模拟器
1. 使用 Xcode 16.0+（推荐 Xcode 16 / Xcode 26，支持 iOS 17.0 ~ iOS 26+）打开 `KIWI.xcodeproj`。
2. 在 **Signing & Capabilities** 中将 `KIWI` 与 `KIWIWidgets` 两个 Target 的 Team 切换为你的 Apple ID（若使用个人免费证书且提示 App Group 冲突，可将两处的 App Group ID 改为自定义后缀，应用已内置 `.standard` 自动回退保护，零配置即可直接跑通）。
3. 选择你的 iPhone 真机或模拟器，点击 **Run (`⌘R`)**。

### 2. 同步电脑端 Antigravity / Codex CLI 实时额度到 iPhone 小组件
在运行 Antigravity 或 Codex CLI 的电脑上执行：
```bash
python Scripts/kiwi_quota_bridge.py --port 8765
```
随后在 iPhone 端 **KIWI -> AI 额度 -> Desktop Quota Bridge** 中填入终端输出的局域网地址（如 `http://192.168.1.x:8765/api/v1/quota`），点击「立即同步」即可将实时额度投射到桌面小组件！

### 3. 直接在浏览器预览交互效果
直接打开 [`Preview/index.html`](Preview/index.html)，即可免编译体验 **Liquid Glass 极透明 / 高斯模糊毛玻璃 / Google MD3 / VTimer 纯粹点阵** 四种风格的实时切换效果。
