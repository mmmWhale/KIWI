# KIWI iOS / SwiftUI / WidgetKit 工程行为准则

## 1. 核心视觉与架构不变量（严禁拆东墙补西墙）
修改任何 UI、布局或小组件渲染逻辑前，必须先核对以下不变量，禁止为满足局部需求破坏已有约束：
- **iPhone Duo 真实机型比例锁定**：闭合外屏固定基准 `362 × 524`，展开双屏固定基准 `740 × 524`，90° 悬停固定基准 `548 × 516`；一律使用统一等比缩放，**禁止**动态拉伸或压扁 `canonH` 凑满视口。
- **对齐与安全区**：展开双屏下 `KIWI` 标题、顶部选项栏与 Duo 模型左侧须保持视觉一线对齐；闭合外屏不得出现圆角裁切标题；页面主标题与导航栏操作项须兼容 iOS 27 竖向侧栏（Vertical Bar）。
- **WidgetKit Clear / Tinted 渲染一致性**：非白色点阵与同步文案在透明/色调模式下通过 `KIWIWidgetBitmapRenderer` + `.widgetAccentedRenderingMode(.fullColor)` 渲染时，必须保持原生字号 1:1 比例，禁止无约束 `.resizable().aspectRatio(.fit)` 导致文本异常缩小。
- **跨进程共享持久化**：`KIWI` 与 `KIWIWidgets` 之间的数据持久化使用 `KIWIStore.sharedContainerURL` 下的原子 JSON 文件，App Group ID 与容器 URL 每进程仅解析并缓存一次；禁止在常规读写路径调用 `UserDefaults(suiteName:)` 触发 `CFPrefsPlistSource ... detaching from cfprefsd`。

## 2. SwiftUI / iOS 27 稳定性红线（绝对禁止）
- **禁止 `.drawingGroup()` 包裹重型/UIKit 视图树**：严禁对包含 `ScrollView`、`List`、`.refreshable`、`LazyVStack/LazyVGrid`、`TextField`、`TimelineView` 或大量 `Canvas` 的容器添加 `.drawingGroup()`，也禁止为实现折叠/切换动画复制整棵设备或组件视图树。
- **禁止 `ToolbarItem` 几何反馈循环**：严禁在 `ToolbarItem` 内通过 `.onGeometryChange` / `GeometryReader` 反向修改 `@State` 去驱动同一 `ToolbarItem` 的 `padding` 或 `frame`（在 iOS 27 液态玻璃导航栏易触发 `UINavigationBar` / `AttributeGraph` 布局递归或启动崩溃）。
- **禁止 `ToolbarItem` 内切换视图身份**：刷新按钮等控件不得用 `if/else` 在 `ProgressView()` 与 `Image` 之间切换（iOS 27 Liquid Glass 会渲染出异常大圆点），须保持单一稳定 SF Symbol 身份并配合 `.symbolEffect`。
- **禁止冷启动主线程同步阻塞**：`KIWIStore.init()` 及 `@MainActor` 启动首帧路径中，严禁同步执行 Keychain 批量迁移（`SecItem*` 循环）、`UserDefaults.dictionaryRepresentation()` 或大文件写盘；此类任务必须异步放入后台队列并做好锁去重。
- **禁止在 `View` 的 `@State` 默认值中直接读取全局 `@MainActor` 单例**：应由父视图显式传参，或在安全生命周期内同步。
- **控制 `Canvas` 离屏阴影开销**：同一屏幕存在多个点阵 `Canvas` 时，单次绘制最多使用 1 层 `context.drawLayer(.shadow)` 宽辉光，其余光晕优先用零离屏缓冲的描边/填充实现。

## 3. 工程纪律与排障原则
- **严禁把“编译通过”当成“功能正常”**：`xcodebuild` 通过仅证明语法与类型正确，不能证明视觉效果、动画或真机运行态正常。交付时必须明确区分“已编译验证”与“需真机确认”的范围。
- **崩溃/卡死必须先拿证据再动手**：遇到真机启动崩溃、卡死或系统异常，优先向用户索要 Xcode 控制台日志与崩溃线程调用栈，定位确切根因后再实施最小改动，禁止盲猜连续打补丁。
- **简单稳健优先**：优先使用原生、低风险、视图身份稳定的实现。如某需求必须使用脆弱 hack（如位图替代原生文本、替换 `UISceneDelegate`、复杂几何测量），必须先说明风险与替代方案并获得用户确认。
- **小步改动与双目标验证**：每次只聚焦 1 个明确问题或一组强相关小项，保持 diff 最小且可独立回滚；修改代码后必须验证 `KIWI` 主应用与 `KIWIWidgets` 扩展双目标均零错误、零警告编译通过。
