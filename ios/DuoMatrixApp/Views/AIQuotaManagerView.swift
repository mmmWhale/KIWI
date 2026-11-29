import SwiftUI
import WidgetKit

// MARK: - AI Quota Manager & Theme / Widget Editors inside Host App
public struct AIQuotaManagerView: View {
    @EnvironmentObject private var store: AppGroupStore
    @Binding var isSyncing: Bool
    @State private var showingAddSheet = false

    public var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("已连接 \(store.aiQuotas.count) 个 AI 平台")
                            .font(.headline)
                        Text("支持 API Key 自动拉取余额及订阅制窗口重置倒计时")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        Task { await syncAll() }
                    } label: {
                        Label(isSyncing ? "同步中" : "刷新全部", systemImage: "arrow.clockwise")
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                    }
                    .liquidGlassCard(config: store.glassConfig, cornerRadius: 16, isSubCard: true)
                }
                .padding(.bottom, 4)

                ForEach($store.aiQuotas) { $quota in
                    AIQuotaEditorCard(quota: $quota)
                }

                Button {
                    store.aiQuotas.append(
                        AIPlatformQuota(
                            provider: .custom,
                            customTitle: "Custom LLM Gateway",
                            planLabel: "API Credits",
                            billingMode: .apiBalance,
                            unitSymbol: "$",
                            totalQuota: 100,
                            remainingQuota: 80
                        )
                    )
                } label: {
                    Label("添加自定义 AI 平台额度监控", systemImage: "plus.circle.fill")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .liquidGlassCard(config: store.glassConfig, cornerRadius: 18, isSubCard: true)
            }
            .padding()
        }
    }

    private func syncAll() async {
        isSyncing = true
        var keys: [UUID: String] = [:]
        for q in store.aiQuotas {
            if let k = store.readAPIKey(for: q.id) {
                keys[q.id] = k
            }
        }
        let refreshed = await AIQuotaService.shared.refreshAllQuotas(store.aiQuotas, apiKeys: keys)
        store.aiQuotas = refreshed
        WidgetCenter.shared.reloadAllTimelines()
        isSyncing = false
    }
}

struct AIQuotaEditorCard: View {
    @EnvironmentObject private var store: AppGroupStore
    @Binding var quota: AIPlatformQuota
    @State private var apiKeyInput: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: quota.provider.systemSymbol)
                    .foregroundStyle(quota.provider.brandColor)
                TextField("平台名称", text: $quota.customTitle)
                    .font(.headline)
                Spacer()
                Toggle("外屏置顶", isOn: $quota.isPinnedToCover)
                    .labelsHidden()
                DotMatrixText(
                    quota.matrixValueText,
                    dotSize: 2.8,
                    dotSpacing: 1.0,
                    activeColor: store.glassConfig.palette.primaryColor,
                    useSquareDots: store.glassConfig.squareMatrixDots
                )
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading) {
                    Text("剩余额度 (\(quota.unitSymbol))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Slider(value: $quota.remainingQuota, in: 0...max(1, quota.totalQuota))
                        .tint(store.glassConfig.palette.primaryColor)
                }
                VStack(alignment: .trailing) {
                    Text("总额度: \(Int(quota.totalQuota))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if let reset = quota.resetCountdownString() {
                        Text("重置: \(reset)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(store.glassConfig.palette.primaryColor)
                    }
                }
            }

            if quota.billingMode == .apiBalance {
                HStack {
                    SecureField("API Key (安全存储于 iOS Keychain)", text: $apiKeyInput)
                        .textFieldStyle(.plain)
                        .font(.caption)
                    Button("保存密钥") {
                        store.saveAPIKey(apiKeyInput, for: quota.id)
                    }
                    .font(.caption.bold())
                }
                .padding(8)
                .background(.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .padding(16)
        .liquidGlassCard(config: store.glassConfig, cornerRadius: 20, isSubCard: true)
    }
}

public struct ThemeGlassCustomizerView: View {
    @EnvironmentObject private var store: AppGroupStore

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("vTimer 点阵色彩方案")
                        .font(.headline)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 135))], spacing: 10) {
                        ForEach(MatrixPalette.allCases) { palette in
                            Button {
                                store.glassConfig.palette = palette
                            } label: {
                                HStack {
                                    Circle()
                                        .fill(palette.primaryColor)
                                        .frame(width: 14, height: 14)
                                    Text(palette.displayName)
                                        .font(.caption.weight(.medium))
                                    Spacer()
                                }
                                .padding(10)
                            }
                            .buttonStyle(.plain)
                            .liquidGlassCard(config: store.glassConfig, cornerRadius: 14, isSubCard: true)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("iOS 27 Liquid Glass 光学参数")
                        .font(.headline)

                    Picker("材质模式", selection: $store.glassConfig.mode) {
                        ForEach(LiquidGlassStyleMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    LabeledSlider(title: "玻璃雾化度 (Frost)", value: $store.glassConfig.frostIntensity)
                    LabeledSlider(title: "边缘高光折射 (Refraction)", value: $store.glassConfig.refractionRim)
                    LabeledSlider(title: "环境染色强度 (Tint)", value: $store.glassConfig.tintStrength, range: 0...0.45)

                    Toggle("使用方型像素点阵 (Square LED Matrix)", isOn: $store.glassConfig.squareMatrixDots)
                        .font(.subheadline)
                }
                .padding(16)
                .liquidGlassCard(config: store.glassConfig, cornerRadius: 22, isSubCard: true)
            }
            .padding()
        }
    }
}

struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    var range: ClosedRange<Double> = 0...1

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.caption)
                Spacer()
                Text(String(format: "%.0f%%", value * 100))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: $value, in: range)
        }
    }
}

public struct WidgetEditorsView: View {
    @EnvironmentObject private var store: AppGroupStore

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("倒计时与 vTimer 时间点阵")
                        .font(.headline)
                    ForEach($store.countdownEvents) { $event in
                        VStack(alignment: .leading, spacing: 8) {
                            TextField("事件标题", text: $event.title)
                                .font(.subheadline.bold())
                            DatePicker("目标日期", selection: $event.targetDate, displayedComponents: [.date, .hourAndMinute])
                                .font(.caption)
                            Picker("点阵进度维度", selection: $event.progressScope) {
                                ForEach(TimeProgressScope.allCases) { scope in
                                    Text(scope.label).tag(scope)
                                }
                            }
                            .pickerStyle(.segmented)
                        }
                        .padding(12)
                        .liquidGlassCard(config: store.glassConfig, cornerRadius: 16, isSubCard: true)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("大文件夹桌面启动器 (\(store.largeFolder.folderTitle))")
                        .font(.headline)
                    TextField("文件夹标题", text: $store.largeFolder.folderTitle)
                        .textFieldStyle(.roundedBorder)
                    ForEach(store.largeFolder.items) { app in
                        HStack {
                            Image(systemName: app.systemIcon)
                            Text(app.name).font(.subheadline)
                            Spacer()
                            Text(app.urlScheme)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }
                .padding(16)
                .liquidGlassCard(config: store.glassConfig, cornerRadius: 20, isSubCard: true)
            }
            .padding()
        }
    }
}
