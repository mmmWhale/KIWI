# KIWI · 专为 iPhone Duo 设计的 iOS 27 极透液态玻璃与辉光点阵小组件应用

**KIWI** 是一款专为 **iPhone Duo**（5.4″ 外屏 & 7.6″ 展开态纳米纹理内屏）量身打造的原生 SwiftUI + WidgetKit 桌面小组件应用，全面支持最新 **iOS 27 SDK**。首页以 **5H 实时窗口额度** 与 **7D 周额度** 双维监控为核心，结合三层荧光辉光点阵数字、真正的多行二维圆点矩阵、高透光棱镜折射 **Liquid Glass** 以及可独立配置外观的 **透明大文件夹**。

---

## 核心设计亮点

### 1. 专为 iPhone Duo 折叠屏多形态与 iOS 27 SDK 打造
- **展开态 7.6″ 全屏模式 (`unfoldedBook`)**：符合右手单手握持人体工学，自动在**屏幕右侧**呈现悬浮液态玻璃导航栏（Right-Side Liquid Glass Rail），配合避让中轴折痕的双页画布，并支持 `.systemExtraLarge` 超宽幅小组件。
- **悬停支架态 90°–120° 模式 (`tabletopFlex`)**：半折叠立于桌面时，上屏呈现各 AI 平台常亮看板，中轴留出折痕安全带，下屏化为触控快捷大文件夹与底部导航底座。
- **闭合态 5.4″ 外屏模式 (`foldedOuter`)**：自动收拢为单手友好的紧凑流光底栏与单列极简卡片流。

### 2. 真实 AI 平台配额接入（零假数据 · Keychain 加密存储）
- **未接入诚实态 (`--%`)**：彻底移除写死演示假数据，未配置凭证前统一诚实显示 `--%` / `WK --%`。
- **多渠道真实 API 直连与本地 CLI 桥接**：
  - **Claude Code**：支持系统 Keychain 存储 OAuth Token，直连 `https://api.anthropic.com/api/oauth/usage` 获取真实 `five_hour` 与 `seven_day` 配额利用率。
  - **OpenAI Codex**：支持直连 `https://chatgpt.com/backend-api/wham/usage`（读取真实 5H `primary_window` 与 7D `secondary_window`）及 OpenAI Organization Costs API。
  - **Cursor / OpenRouter / DeepSeek**：分别直连 `cursor.com/api/usage`、`openrouter.ai/api/v1/credits` 与 `api.deepseek.com/user/balance`。
  - **非局域网（5G 外出）安全远程同步方案**：
    - **零端口私有 GitHub Gist 中继（推荐）**：电脑端运行 `python Scripts/kiwi_quota_bridge.py --gist-id <GIST_ID> --gist-token <GIST_PAT> --e2e-key <口令>`，每 3 分钟将 **AES-256-GCM + HKDF-SHA256** 加密后的配额密文推送至私有 Gist（无需公网 IP 或端口映射），手机端在 KIWI 中填入 `gist://<GIST_ID>` 与解密口令（通过原生 `CryptoKit` 端到端解密）。
    - **HTTPS 安全中继（Cloudflare Worker / Tailscale / Cloudflare Tunnel）**：内置 [Scripts/cloudflare_worker_relay.js](Scripts/cloudflare_worker_relay.js) 轻量中继模板，支持 Bearer Token 常量时间鉴权与强制公网 HTTPS（自动拦截公网明文 HTTP）。
    - **URL 推送**：支持 `kiwi://update-quota?...` 快捷指令实时推送。
- **单/多平台同屏组件 & 50% 中线 1:1 点阵**：内置 `KIWIMultiPlatformWidget`（多平台同屏单控件）与各平台独立控件，左侧 5H 点阵与右侧严格从 **50% 垂直中线**起排的 7 行圆点矩阵共用 `DotMatrixPixel.draw`，圆圈直径像素级一致。

### 4. 大文件夹本地应用扫描、真实图标与独立外观 (`LocalAppDiscoveryService`)
- **本机应用配置**：内置 48 款高频 iOS 应用 `LSApplicationQueriesSchemes` 真机安装检测（`UIApplication.shared.canOpenURL`），支持搜索任意本地安装应用自动拉取真实 App 图标与 Bundle ID、支持从手机相册选择自定义图标，并可通过快捷指令（`shortcuts://run-shortcut?name=...`）唤起任意无公开 Scheme 的本机应用。
- **独立外观 (`FolderStyleSettings`)**：每个大文件夹 (`2×2` ~ `4×4`) 可脱离全局主题单独设置极透/无框/毛玻璃/MD3、透明度与圆角曲率。

---

## 快速运行与预览

1. **Xcode 27 / 16+ 编译运行**：在 Mac 上打开 `KIWI.xcodeproj`，选择 iPhone Duo 或任意 iPhone 模拟器/真机即可运行。
2. **电脑端 5H & 周额度实时桥接**：运行 `python Scripts/kiwi_quota_bridge.py --port 8765`（默认监听 `0.0.0.0:8765` 支持同一 Wi-Fi 手机直连；若仅配合本机隧道可加 `--host 127.0.0.1`），将终端输出的局域网地址填入应用「额度配置」页即可同步。
3. **浏览器双屏交互预览**：直接双击打开 [`Preview/index.html`](Preview/index.html)，体验 iPhone Duo 7.6″ 展开内屏 / 5.4″ 外屏切换、二维圆点矩阵、点阵辉光及大文件夹独立设置。
