# KIWI · Liquid Glass & 点阵数字 iOS 全能小组件工坊

**KIWI** 是一款专为 iPhone 打造的原生 SwiftUI + WidgetKit 桌面与锁屏小组件应用。融合了 **5×7 / 11×11 精密圆点数字视觉** 与 **iOS 26 光学液态玻璃（Liquid Glass）** 设计语言，支持在 **Liquid Glass 极透明**、**高斯磨砂毛玻璃**、**Google Material Design 3 (MD3)** 与 **纯粹点阵极简** 四大风格间一键切换。

---

## 核心特性一览

### 1. 四大 UI 材质风格自由切换（支持全局 & 长按单个小组件独立覆盖）
- **Liquid Glass 极透明**：超低底色透光度 + 135° 非对称菲涅尔边缘高光折射 + `.containerBackground` 原生系统透明适配，让 iPhone 壁纸自然透出。
- **高斯磨砂毛玻璃 (Frosted Blur)**：高饱和度空间感 `.ultraThinMaterial` 高斯柔光散射与温润磨砂边框。
- **Google Material Design 3 (MD3)**：动态 Tonal Surface 色板、大圆角胶囊容器与带断点圆点的 MD3 进度轨道。
- **纯粹点阵极简 (Pure Dot-Matrix)**：哑光炭黑微点底纹 + 光学纯白点阵数字与朱砂信号红焦点。

### 2. 双形态可视化：时间块进度条 + 精密圆环
- **三种时间块进度形态**：支持 **竖向胶囊块 (`||||`)**、**斜线刻度 (`////`)** 与 **圆点矩阵 (`••••`)**，宽间距呼吸感排布。
- **精密圆环仪表**：24 刻度径向精密圆环与多层同心圆环 (`KIWIConcentricRings`)。

### 3. 七款桌面与锁屏小组件 (`KIWIWidgets`)
| 小组件名称 | 支持尺寸 | 功能亮点 |
| :--- | :--- | :--- |
| **AI 额度监控 (`KIWIQuotaWidget`)** | 小 / 中 / 大 / 锁屏 | 实时监控 **Antigravity**、**OpenAI Codex**、**Claude Code**、**Cursor**、**OpenRouter**、**DeepSeek** 剩余额度与 5H 滚动重置倒计时，支持桌面交互刷新 |
| **点阵倒计时与时间感知 (`KIWICountdownWidget`)** | 小 / 中 / 大 | 点阵数字倒计时、机械分体翻页卡片 + 100 珠年度进度矩阵与 30 天月度矩阵 |
| **系统性能监控 (`KIWISystemWidget`)** | 小 / 中 / 大 / 锁屏 | 基于 Darwin Mach 内核 (`host_processor_info` & `host_statistics64`) 实时采样多核 CPU 负载、活跃内存、剩余存储与电池状态 |
| **点阵气象站 (`KIWIWeatherWidget`)** | 小 / 中 / 大 | 免 API Key 接入 Open-Meteo 实时天气、11×11 点阵天气图标、湿度/UV 双环与逐小时预报 |
| **点阵月历与日程 (`KIWICalendarWidget`)** | 小 / 中 / 大 | 点阵大号今日日期、全月矩阵网格 + `EventKit` 系统日历近期事项同步 |
| **透明大文件夹 (`KIWILargeFolderWidget`)** | 小 / 中 / 大 | 支持 `2×2`、`2×4`、`3×3`、`3×4` 多应用桌面启动器，内置 24 款高频应用并支持自定义 URL Scheme，点击图标直达 |
| **KIWI Bento 全能看板 (`KIWIBentoWidget`)** | 大号 (4×4) | 单卡片优雅集成点阵时钟、实时天气、AI 额度、同心 CPU/RAM 环与四宫格快捷栏 |

---

## 快速运行指南

1. 在 Mac 上用 **Xcode 16+** 打开 `KIWI.xcodeproj`，选择你的开发 Team 即可编译运行至 iPhone 或模拟器。
2. 同步电脑端 Antigravity / Codex CLI 实时额度：
   ```bash
   python Scripts/kiwi_quota_bridge.py --port 8765
   ```
   在 iPhone 端 KIWI 的 **AI 额度 -> Desktop Quota Bridge** 中填入终端显示的局域网地址即可实时刷新。
3. 在 Windows / macOS 浏览器中直接打开 [`Preview/index.html`](Preview/index.html)，可免编译交互体验四种风格与所有小组件布局。
