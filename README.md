# Duo · iPhone 组件工作室

Duo 是一款中文 SwiftUI 应用，包含七个可以单独添加到主屏幕的 WidgetKit 小组件。最低支持 iOS 18，使用 Xcode 26 或更高版本打开 `Duo.xcodeproj`。工程内含所有 iOS 资源，无需安装 Swift 第三方依赖。

![iPhone Duo 折叠模拟设备的离线预览](Duo-preview.png)

## 首页设备预览

首页的 iPhone Duo 是一台概念双屏折叠设备。点选七类控件中的任意一项，即可在模拟内屏上查看该控件。合拢后，外屏继续显示同一控件。预览复用应用中的控件视图与当前读数，点「配置控件」可进入对应设置。

选「展开」「书本」「半折」或「合拢」会分别切换到 180°、120°、90° 或 0°。拖动滑块可停在任意角度，播放按钮可连续演示并中途暂停。开启系统「减弱动态效果」时，姿态直接切换。选择控件或折叠角度仅影响预览。「默认风格」会同时更新应用和跟随默认风格的桌面组件。

在 Windows 或 Mac 上也可直接打开 [离线交互预览](Duo-Simulator.html)，体验控件选择与开合动画。该文件内嵌壁纸和点阵字体，时钟与日历取本机时间，其余数据为示例。[查看折叠演示动图](Duo-fold.gif)

点阵外观参考 vTimer 商店截图中的「9999 天」组件。截图可直接核对数字 9 的笔画、暗格和字距，其余数字和标点按同一网格绘制。应用、WidgetKit 和离线预览共用同一套字形。[Duo 时钟近景](Duo-matrix.png) · [vTimer 官方展示页](https://apps.apple.com/cn/app/id6756300499)

## 在 iPhone 上运行

1. 在 Mac 上打开 `Duo.xcodeproj`，选择 **Duo** scheme。在模拟器上选择 iOS 18 或更高版本。要体验原生 Liquid Glass，请选择 iOS 26 或更高版本。
2. 安装到真机时，在 `Config/Duo.xcconfig` 把 `DUO_BUNDLE_PREFIX` 改为自己的唯一反向域名前缀。为 **Duo** 和 **DuoWidgets** 两个 target 选择同一签名团队。在 Signing & Capabilities 中为两者启用同一个 App Group，标识符为 `group.<你的前缀>.duo`。
3. 在 Xcode 点 Run，首次打开应用。长按主屏幕空白处，进入「编辑 → 添加小组件」，搜索 **Duo**，选择组件及尺寸。
4. 长按已添加的小组件，进入「编辑小组件」。每个实例均可选择外观，额度组件还可单独选择平台窗口。

仅构建模拟器版本时也可以运行：

```sh
xcodebuild -project Duo.xcodeproj -scheme Duo -configuration Debug \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

## 组件

| 组件 | 操作与数据来源 |
| --- | --- |
| 点阵时钟 | 每位数字由 5 × 7 个圆角方格组成。炭灰色表面保留未点亮的格子，白色亮格带柔光。时钟显示当地 24 小时时间，桌面小组件由 SwiftUI 动态日期视图推进。 |
| 专注倒计时 | 支持自选时长或目标日期、开始、暂停、继续和复位。开始后会保存截止时间，关闭应用后可继续显示。 |
| 日历 | 周一开头的公历月视图，在应用内切换月份，桌面显示本月并标出今天。 |
| 平台额度 | 在同一局域网配对电脑，查看 Codex、Antigravity 和 Claude Code 的用量。每份组件可选独立窗口，也支持离线 JSON。 |
| 系统监控 | 前台约每 2 秒采样设备 CPU 和内存。CPU 根据系统忙碌与总计数的增量求得。内存按活跃、有线和压缩页占物理内存的比例估算。桌面为带时间的采样快照。 |
| 天气 | 默认上海，可搜索并选择其他城市。显示气温、天气和观测时间，暂时离线时保留最近成功读数。数据来自 [Open-Meteo](https://open-meteo.com/en/docs)。 |
| 应用文件夹 | 手动添加应用启动链接、通用链接或命名快捷指令，可编辑、删除和排序。中号有 4 个直达入口，大号有 12 个，小号点开完整文件夹。 |

工作室可切换 Liquid Glass、高斯模糊玻璃和 Material Design 风格。iOS 26 起，应用内使用系统的 clear glass。较早系统使用透明渐变和描边。玻璃在真实壁纸上的呈现取决于主屏幕自定义面板的「透明」设置。进度条和圆环适用于倒计时、额度和系统监控。[Apple 小组件外观说明](https://developer.apple.com/documentation/widgetkit/optimizing-your-widget-for-accented-rendering-mode-and-liquid-glass)

天气组件约 30 分钟后请求下一次刷新，额度与系统监控组件约 15 分钟后请求刷新。WidgetKit 决定实际刷新时机。倒计时数字和进度使用系统动态视图。[Apple 小组件刷新说明](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date/)

## 在同一局域网查看实时额度

电脑与 iPhone 连接同一可信 Wi-Fi 或局域网。电脑端需要 Python 3.10+。以下命令在工程根目录执行，Windows 可将 `python3` 换成 `py -3`。

1. 安装桥接程序依赖，然后运行下面的命令。将 `192.168.1.20` 换成电脑在该网络的实际 IPv4 地址。程序只在这个私有地址上监听，关闭终端即停止共享。

   ```sh
   python3 -m pip install -r Tools/requirements.txt
   python3 Tools/quota_bridge.py --bind 192.168.1.20
   ```

2. 在 Duo 打开「平台额度 → 扫描电脑上的二维码」，扫描自己电脑的终端，再点「配对并查看额度」并允许本地网络访问。也可手动粘贴配对码。配对码五分钟内可使用一次。每次启动桥接程序都会换证书和配对码，请重新扫码。
3. 额度页列出各平台的用量、采样和重置时间。前台每次成功读取后约 3 秒再检查，更改立即反映在下一次读取中。网络失败时保留已有快照，按 6 至 30 秒间隔重试。超过 2 分钟没有新采样会标注「等平台更新」，窗口到期后显示「上期数据」。
4. 主屏幕可同时放置多份「平台额度」，分别选择平台与窗口。组件在 WidgetKit 分配刷新机会时尝试读取；时间线保留实际采样时间。锁屏或离开局域网会限制可用数据。[Apple 刷新机制](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date/)

### 三个平台的数据来源

| 平台 | 如何接入 | 数据何时变化 |
| --- | --- | --- |
| Codex | 在电脑本机登录 Codex CLI，运行桥接程序。使用 `--codex` 可指定 CLI 路径，`--no-codex` 可只服务其他平台。 | 通过本机 stdio 读取 `account/rateLimits/read`。收到 `account/rateLimits/updated` 后重新读取全部窗口，空闲时约每 30 秒补读一次。 |
| Antigravity | 在支持额度字段的 Antigravity CLI 中，将 `/statusline` 的执行命令设置为 `python3 "/绝对路径/Tools/quota_export.py" antigravity`。 | 状态栏提供 `quota` 时更新各模型窗口。平台只给剩余额度单位数时，按原始单位显示。 |
| Claude Code | 在 Claude Code 的 `statusLine` 命令中运行 `python3 "/绝对路径/Tools/quota_export.py" claude`。 | CLI 提供 `rate_limits` 时更新 5 小时、7 天或可用的支出窗口，取决于账户和 CLI 版本。 |

Windows 的状态栏命令同样可使用 `py -3` 和脚本的绝对路径。已有自定义状态栏时可在现有脚本中把相同的标准输入转交导出器。未登录、CLI 版本缺少字段或平台未上报时，界面会显示暂无读数或上次采样时间。CLI 上报时间可能晚于平台实际用量变化。[Codex 协议](https://developers.openai.com/codex/app-server/) · [Antigravity 状态栏](https://antigravity.google/docs/cli/statusline/) · [Claude Code 状态栏](https://code.claude.com/docs/en/statusline)

### 配对和隐私

- iPhone 固定校验二维码中的证书 SHA-256 指纹，并检查服务器身份。连接使用 TLS 1.3。一次性配对码成功兑换后，手机把独立的额度读取令牌保存为本设备解锁时可访问的钥匙串条目，只与已签名的 Duo 组件共享。无需安装根证书。[Apple 钥匙串与 App Group](https://developer.apple.com/documentation/security/sharing-access-to-keychain-items-among-a-collection-of-apps)
- 桥接程序只接受私有 IPv4 来源，只提供配对和读取额度两个接口。iPhone 只接收平台、窗口、用量、采样与重置时间。电脑端适配器从官方 CLI 提供的数据中选取额度字段，平台密钥、登录 Cookie、邮箱及对话内容不会发给手机。
- 电脑缓存位于当前用户目录，Windows 为 `%LOCALAPPDATA%\DuoQuota\quota.json`，macOS 为 `~/.local/share/DuoQuota/quota.json`。手机快照使用完整文件保护并排除系统备份。iPhone 可在「断开并清除本机额度」移除配对凭据和快照；要让已发出的令牌在电脑端失效，停止桥接程序。
- 配对成功前，能看到配对码且能连到电脑的人也能抢先配对。只在自己的设备间扫码，勿将终端画面分享给他人。桌面小组件可能向能看到手机屏幕的人展示用量。零风险无法保证。
- 历史版本保存的普通 HTTPS 订阅停止联网，当前缓存迁移为离线快照。需要持续更新时请使用局域网配对。

### 离线导入

可用 `python3 Tools/quota_export.py codex --out quota.json` 导出一次快照，通过「平台额度 → 导入离线快照」读取。导入后会断开当前配对。

其他平台可按以下格式接入。示例中的数值仅用于说明。百分比字段表示**已用**比例，只有剩余单位数的平台可用 `remainingAmount` 代替 `usedPercent`。同一平台内每个窗口的名称应唯一。时间使用带时区的 ISO 8601 格式。

```json
{
  "updatedAt": "2026-12-01T00:00:00Z",
  "quotas": [
    {
      "platform": "Codex",
      "window": "5h",
      "usedPercent": 24,
      "measuredAt": "2026-12-01T00:00:00Z",
      "resetsAt": "2026-12-01T03:00:00Z"
    },
    {
      "platform": "Antigravity",
      "window": "模型组 · 周额度",
      "usedPercent": 12
    }
  ]
}
```

## 验证

安装电脑端依赖后，通过 `python3 -m unittest discover -s Tools` 运行测试。测试用合成额度在本机回环地址建立 TLS 连接，覆盖配对过期、凭据复用拒绝、只读访问、证书不匹配、数据变化与去重、三平台字段转换和 Codex 更新通知。已在 Windows 进行 Swift 语法、工程引用与资源检查。未连接个人 AI 账户，Xcode 编译、iPhone 双设备配对及桌面刷新仍待真机验证。
