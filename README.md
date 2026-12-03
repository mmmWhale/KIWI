# KIWI · 专为 iPhone Duo 设计的 iOS 27 极透液态玻璃与辉光点阵小组件应用

**KIWI** 是一款专为 **iPhone Duo**（5.4″ 外屏 & 7.6″ 展开态纳米纹理内屏）量身打造的原生 SwiftUI + WidgetKit 桌面小组件应用，全面支持最新 **iOS 27 SDK**。首页以 **5H 实时窗口额度** 与 **7D 周额度** 双维监控为核心，结合三层荧光辉光点阵数字、真正的多行二维圆点矩阵、高透光棱镜折射 **Liquid Glass** 以及可独立配置外观的 **透明大文件夹**。

---

## 核心设计亮点

### 1. 专为 iPhone Duo 折叠屏多形态与 iOS 27 SDK 打造
- **原生垂直导航栏适配 (`TabView` + `Tab`)**：全面遵循苹果 iOS 27 / iPhone Duo 官方规范，展开态横屏及外屏下系统自动将 5 个导航标签归位至右侧电量/5G 状态栏图标正下方的 Liquid Glass 垂直栏；竖屏自动回归底部悬浮标签栏。
- **多形态自适应画布**：展开态 7.6″ (`unfoldedBook`) 双页画布、悬停支架态 (`tabletopFlex`) 上下分区、闭合态 5.4″ (`foldedOuter`) 紧凑流式布局自动切换。

### 2. 真实 AI 平台配额接入（零假数据 · Keychain 加密存储）
- **未接入诚实态 (`--%`)**：彻底移除写死演示假数据，未配置凭证前统一诚实显示 `--%` / `WK --%`。
- **多渠道真实 API 直连与本地 CLI 桥接**：
  - **Claude Code**：支持系统 Keychain 存储 OAuth Token，直连 `https://api.anthropic.com/api/oauth/usage` 获取真实 `five_hour` 与 `seven_day` 配额利用率。
  - **OpenAI Codex**：支持 OAuth Token 自动续期并直连 `https://chatgpt.com/backend-api/wham/usage`（按各窗口 `limit_window_seconds` 与 `reset_after_seconds` 精准映射 5H / 7D 窗口，兼容仅周额度账号并完整保留 `quotaWindows`）及 OpenAI Organization Costs API。
  - **Google Antigravity**：自动识别 Windows / macOS / Linux，无参数运行 `python3 Scripts/kiwi_quota_bridge.py` 即**默认自动检测并安装官方 Antigravity CLI (`agy`)**（首次安装后需运行一次 `agy` 完成 Google 登录；如需跳过可加 `--skip-install`），按优先级依次调用 `agy -p /usage --output-format json`、运行中的桌面端本地 Language Server（单模型组选取并过滤禁用项）、本地 StatusLine 快照 / Cloud Code 配额接口；上游不可用时诚实标记 `quotaStatus: "unknown"` 且不以历史日志伪造配额百分比。
  - **Cursor / OpenRouter / DeepSeek**：分别直连 `cursor.com/api/usage`、`openrouter.ai/api/v1/credits` 与 `api.deepseek.com/user/balance`。
  - **非局域网（5G 外出）安全远程同步方案**：
    - **零端口私有 GitHub Gist 中继（推荐）**：电脑端运行 `python3 Scripts/kiwi_quota_bridge.py --gist-id <GIST_ID> --gist-token <GIST_PAT> --e2e-key <口令>`（亦支持通过环境变量 `KIWI_GIST_ID` / `KIWI_GIST_TOKEN` / `KIWI_E2E_KEY` 零参数启动，并默认自动检测安装 `agy`），每 3 分钟将 **AES-256-GCM + HKDF-SHA256** 加密后的配额密文推送至私有 Gist（默认纯推送不监听本地端口、避免 8765 冲突；采集全部失败时自动跳过推送不覆盖云端旧快照；如需同时开局域网服务可附加 `--serve-http`），手机端在 KIWI 中填入 `gist://<GIST_ID>` 与解密口令（通过原生 `CryptoKit` 端到端解密）。
    - **HTTPS 安全中继（Cloudflare Worker / Tailscale / Cloudflare Tunnel）**：内置 [Scripts/cloudflare_worker_relay.js](Scripts/cloudflare_worker_relay.js) 轻量中继模板，支持 Bearer Token 常量时间鉴权与强制公网 HTTPS（自动拦截公网明文 HTTP）。
    - **URL 推送**：支持 `kiwi://update-quota?...` 快捷指令实时推送。
- **单/多平台同屏组件 & 50% 中线 1:1 点阵**：内置 `KIWIMultiPlatformWidget`（多平台同屏单控件）与各平台独立控件，左侧 5H 点阵与右侧严格从 **50% 垂直中线**起排的 7 行圆点矩阵共用 `DotMatrixPixel.draw`，圆圈直径像素级一致。

### 4. 大文件夹本地应用扫描、真实图标与独立外观 (`LocalAppDiscoveryService`)
- **本机应用配置**：内置 48 款高频 iOS 应用 `LSApplicationQueriesSchemes` 真机安装检测（`UIApplication.shared.canOpenURL`），支持搜索任意本地安装应用自动拉取真实 App 图标与 Bundle ID、支持从手机相册选择自定义图标，并可通过快捷指令（`shortcuts://run-shortcut?name=...`）唤起任意无公开 Scheme 的本机应用。
- **独立外观 (`FolderStyleSettings`)**：每个大文件夹 (`2×2` ~ `4×4`) 可脱离全局主题单独设置极透/无框/毛玻璃/MD3、透明度与圆角曲率。

---

## 快速运行与预览

1. **Xcode 16+ / iOS 18–27 编译运行**：在 Mac 上打开 `KIWI.xcodeproj`，选择 iPhone Duo 或任意 iPhone 模拟器/真机即可运行。
2. **电脑端 5H & 周额度实时桥接**：直接无参数运行 `python3 Scripts/kiwi_quota_bridge.py` 即可——脚本会自动检测并安装官方 Antigravity CLI (`agy`) 客户端（若安装失败或超时将打印错误提示与手动安装命令并降级继续启动），随后默认以多线程模式绑定 `0.0.0.0:8765` 并自动生成随机局域网配对 Bearer Token（默认只读关闭 `POST` 写入；若仅配合本机隧道可加 `--host 127.0.0.1`）；若配置了 Gist/Worker 云端推送（命令行或环境变量 `KIWI_GIST_ID` / `KIWI_GIST_TOKEN` / `KIWI_E2E_KEY` / `KIWI_PUSH_URL`）则默认零开放端口纯推送运行（附加 `--serve-http` 可同时开启本地 HTTP 服务）。可选参数：`--skip-install`（跳过 `agy` 自动安装）、`--reinstall-agy`（强制更新/重装 `agy`）、`--install-only`（仅安装 `agy` 后退出）。
3. **浏览器双屏交互预览**：直接双击打开 [`Preview/index.html`](Preview/index.html)，体验 iPhone Duo 7.6″ 展开内屏 / 5.4″ 外屏切换、二维圆点矩阵、点阵辉光及大文件夹独立设置。
