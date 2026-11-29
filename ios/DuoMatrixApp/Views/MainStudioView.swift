import SwiftUI
import WidgetKit

// MARK: - Adaptive iPhone Duo Studio View (5.4" Cover TabView <-> 7.6" Inner Split Studio)
public struct MainStudioView: View {
    @EnvironmentObject private var store: AppGroupStore
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var selectedSection: StudioSection = .aiQuotas
    @State private var isSyncingQuotas = false

    public enum StudioSection: String, CaseIterable, Identifiable {
        case aiQuotas = "AI 额度矩阵"
        case glassTheme = "点阵与液态玻璃"
        case widgetsGallery = "组件库与大文件夹"

        public var id: String { rawValue }
        public var icon: String {
            switch self {
            case .aiQuotas: return "cpu.fill"
            case .glassTheme: return "sparkles.rectangle.stack.fill"
            case .widgetsGallery: return "square.grid.2x2.fill"
            }
        }
    }

    public init() {}

    public var body: some View {
        GeometryReader { proxy in
            let posture = DuoScreenMetrics.posture(for: proxy.size, horizontalSizeClass: horizontalSizeClass)

            ZStack {
                // Ambient studio backdrop simulating iOS 27 dynamic mesh wallpaper
                LinearGradient(
                    colors: [
                        Color(red: 0.05, green: 0.07, blue: 0.13),
                        Color(red: 0.09, green: 0.11, blue: 0.20),
                        store.glassConfig.palette.primaryColor.opacity(0.18)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()

                if posture == .innerUnfolded {
                    // 7.6" Inner Unfolded Display: Side-by-Side Split Studio + Live Widget Preview Stage
                    NavigationSplitView {
                        List(StudioSection.allCases, selection: $selectedSection) { section in
                            Label(section.rawValue, systemImage: section.icon)
                                .tag(section)
                        }
                        .navigationTitle("DuoMatrix")
                    } detail: {
                        HStack(spacing: 20) {
                            detailContent(for: selectedSection)
                                .frame(maxWidth: .infinity)

                            LiveInnerStagePreview(posture: posture)
                                .frame(width: 340)
                        }
                        .padding(20)
                    }
                } else {
                    // 5.4" Outer Cover Display: Compact Tab Navigation
                    TabView(selection: $selectedSection) {
                        NavigationStack {
                            detailContent(for: .aiQuotas)
                                .navigationTitle("AI 额度矩阵")
                        }
                        .tabItem { Label("AI 额度", systemImage: "cpu.fill") }
                        .tag(StudioSection.aiQuotas)

                        NavigationStack {
                            detailContent(for: .glassTheme)
                                .navigationTitle("点阵与液态玻璃")
                        }
                        .tabItem { Label("美化主题", systemImage: "sparkles.rectangle.stack.fill") }
                        .tag(StudioSection.glassTheme)

                        NavigationStack {
                            detailContent(for: .widgetsGallery)
                                .navigationTitle("组件与文件夹")
                        }
                        .tabItem { Label("桌面组件", systemImage: "square.grid.2x2.fill") }
                        .tag(StudioSection.widgetsGallery)
                    }
                    .tint(store.glassConfig.palette.primaryColor)
                }
            }
        }
    }

    @ViewBuilder
    private func detailContent(for section: StudioSection) -> some View {
        switch section {
        case .aiQuotas:
            AIQuotaManagerView(isSyncing: $isSyncingQuotas)
        case .glassTheme:
            ThemeGlassCustomizerView()
        case .widgetsGallery:
            WidgetEditorsView()
        }
    }
}

// MARK: - Live Stage Preview Card on 7.6" Inner Unfolded Screen
struct LiveInnerStagePreview: View {
    @EnvironmentObject private var store: AppGroupStore
    let posture: DuoDisplayPosture

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "rectangle.portrait.split.2x1.fill")
                    .foregroundStyle(store.glassConfig.palette.primaryColor)
                Text(posture.displayName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("实时预览")
                    .font(.caption2)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.ultraThinMaterial, in: Capsule())
            }

            if let topQuota = store.aiQuotas.first {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label(topQuota.customTitle, systemImage: topQuota.provider.systemSymbol)
                            .font(.subheadline.bold())
                        Spacer()
                        Text(topQuota.planLabel)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    DotMatrixText(
                        topQuota.matrixValueText,
                        dotSize: 4.4,
                        dotSpacing: 1.3,
                        activeColor: store.glassConfig.palette.primaryColor,
                        useSquareDots: store.glassConfig.squareMatrixDots
                    )

                    DotMatrixProgressGrid(
                        totalDots: 24,
                        activeDots: Int((topQuota.remainingRatio * 24).rounded()),
                        columns: 24,
                        dotSize: 6.5,
                        spacing: 3.5,
                        activeColor: store.glassConfig.palette.primaryColor
                    )
                }
                .padding(16)
                .liquidGlassCard(config: store.glassConfig, cornerRadius: 24, isSubCard: true)
            }

            Spacer()
        }
        .padding(18)
        .liquidGlassCard(config: store.glassConfig, cornerRadius: 28, isSubCard: false)
    }
}
