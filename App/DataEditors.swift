import SwiftUI
import UniformTypeIdentifiers
import VisionKit
import AVFoundation

struct WeatherEditor: View {
    @EnvironmentObject private var studio: StudioModel
    @State private var query = ""
    @State private var matches: [City] = []
    @State private var feedback: String?
    @State private var busy = false

    var body: some View {
        Section("天气地点") {
            LabeledContent("当前城市", value: studio.board.prefs.city.name)
            TextField("输入城市或拼音", text: $query).submitLabel(.search)
                .onSubmit { search() }
            Button(busy ? "正在请求…" : "查找城市") { search() }
                .disabled(busy || query.trimmingCharacters(in: .whitespaces).count < 2)
            if let feedback { Text(feedback).font(.footnote).foregroundStyle(.secondary) }
            ForEach(matches.indices, id: \.self) { index in
                Button(matches[index].name) {
                    let city = matches[index]
                    busy = true
                    Task {
                        await studio.selectCity(city)
                        matches = []; feedback = nil; busy = false
                    }
                }.disabled(busy)
            }
            Button("刷新天气") {
                busy = true
                Task { await studio.refreshWeather(force: true); busy = false }
            }.disabled(busy)
            if let e = studio.weatherError { Text(e).font(.footnote).foregroundStyle(.secondary) }
            Link("天气数据 · Open-Meteo", destination: URL(string: "https://open-meteo.com/")!)
        }
    }
    private func search() {
        let name = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !busy, name.count >= 2 else { return }
        busy = true; feedback = nil; matches = []
        Task {
            do {
                matches = try await RemoteData.cities(name)
                if matches.isEmpty { feedback = "未找到城市，可以试试拼音或英文名。" }
            } catch { feedback = error.localizedDescription }
            busy = false
        }
    }
}

struct QuotaEditor: View {
    @EnvironmentObject private var studio: StudioModel
    @State private var code = ""
    @State private var pairingTask: Task<Void, Never>?
    @State private var scanner = false
    @Environment(\.scenePhase) private var phase
    @State private var importer = false
    @State private var busy = false
    @State private var feedback: String?

    var body: some View {
        Section {
            if studio.board.prefs.usesPairedQuota {
                LabeledContent("局域网连接", value: studio.quotaError != nil ? "等待重连" :
                                    (studio.lastQuotaContact == nil ? "连接中" : "已连接"))
                if let contact = studio.lastQuotaContact { LabeledContent("最近联系电脑", value: Dates.format(contact, "HH:mm:ss")) }
            }
            SecureField("粘贴电脑端 Duo 配对码", text: $code)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            if DataScannerViewController.isSupported {
                Button("扫描电脑上的二维码") {
                    Task {
                        if await AVCaptureDevice.requestAccess(for: .video), DataScannerViewController.isAvailable {
                            scanner = true
                        } else { feedback = "相机暂不可用，可以手动粘贴电脑上的配对码。" }
                    }
                }.disabled(busy)
            }
            Button(busy ? "正在验证电脑…" : "配对并查看额度") {
                let entered = code
                code = ""
                busy = true; feedback = nil
                pairingTask = Task {
                    do {
                        try await studio.pairQuota(entered)
                    } catch { if !Task.isCancelled { feedback = error.localizedDescription } }
                    busy = false
                }
            }.disabled(busy || code.isEmpty)
            Button("导入离线快照") { importer = true }.disabled(busy)
            if studio.board.prefs.usesPairedQuota || studio.board.feed != nil {
                Button("断开并清除本机额度", role: .destructive) {
                    do { try studio.useOfflineQuota(nil); feedback = nil } catch { feedback = error.localizedDescription }
                }.disabled(busy)
            }
            if let message = feedback ?? studio.quotaError { Text(message).font(.footnote).foregroundStyle(.secondary) }
        } header: { Text("数据来源") } footer: {
            Text("在电脑上运行 quota_bridge.py，保持两台设备连接同一局域网。应用在前台约每 3 秒检查一次电脑，平台最近一次提供读数的时间显示在各额度窗口。")
        }
        .onDisappear { pairingTask?.cancel(); code = "" }
        .sheet(isPresented: $scanner) {
            NavigationStack {
                PairScanner { result in
                    scanner = false
                    switch result {
                    case .success(let value): code = value; feedback = "已识别电脑，点「配对并查看额度」连接。"
                    case .failure(let error): feedback = error.localizedDescription
                    }
                }.navigationTitle("扫描电脑配对码").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { scanner = false } } }
            }
        }
        .onChange(of: phase) { _, new in if new == .background { pairingTask?.cancel(); code = "" } }
        .fileImporter(isPresented: $importer, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let handle = try FileHandle(forReadingFrom: url)
                defer { try? handle.close() }
                let data = try handle.read(upToCount: 256_001) ?? Data()
                let feed = try QuotaFeed.parse(data)
                try studio.useOfflineQuota(feed)
                code = ""; feedback = "已导入 \(feed.quotas.count) 个离线额度窗口。"
            } catch { feedback = error.localizedDescription }
        }
        if let feed = studio.board.feed {
            Section {
                LabeledContent("当前数据源", value: studio.board.prefs.usesPairedQuota ? "已配对的电脑" : "离线快照")
                LabeledContent("快照时间", value: Dates.format(feed.updatedAt, "yyyy/MM/dd HH:mm"))
                if feed.quotas.isEmpty { Text("等待平台提供额度。请确认 Codex 已登录，或在 Antigravity、Claude Code 启用额度状态栏。") }
                if studio.board.prefs.usesPairedQuota {
                    ForEach(["Codex", "Antigravity", "Claude Code"].filter { platform in
                        !feed.quotas.contains { $0.platform == platform }
                    }, id: \.self) { platform in
                        LabeledContent(platform, value: "暂无平台读数").foregroundStyle(.secondary)
                    }
                }
                ForEach(feed.quotas) { row in
                    Button {
                        studio.change { $0.quotaID = row.id }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(row.platform).font(.headline)
                                Text("\(row.window) · \(row.label) \(row.valueText)").font(.subheadline)
                                let measured = row.measuredAt ?? feed.updatedAt
                                Text("\(studio.board.prefs.usesPairedQuota ? row.sampleStatus(at: .now, fallback: feed.updatedAt) : "离线采样") · \(Dates.format(measured, "M/d HH:mm:ss"))")
                                    .font(.caption).foregroundStyle(.secondary)
                                if let end = row.resetsAt {
                                    Text("重置 \(Dates.format(end, "M/d HH:mm"))").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if studio.board.selectedQuota?.id == row.id { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.studioBlue) }
                        }
                    }.foregroundStyle(.primary)
                }
            } header: { Text("在组件上显示的额度窗口") }
        }
    }
}

private struct PairScanner: UIViewControllerRepresentable {
    let result: (Result<String, Error>) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(result) }
    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])],
                                                qualityLevel: .balanced, recognizesMultipleItems: false)
        scanner.delegate = context.coordinator
        let coordinator = context.coordinator
        Task { @MainActor in
            do { try scanner.startScanning() }
            catch { coordinator.finish(.failure(DuoError("相机无法扫描，请粘贴电脑端配对码。"))) }
        }
        return scanner
    }
    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {}
    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }
    @MainActor final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        private var result: ((Result<String, Error>) -> Void)?
        init(_ result: @escaping (Result<String, Error>) -> Void) { self.result = result }
        func finish(_ value: Result<String, Error>) { let callback = result; result = nil; callback?(value) }
        func dataScanner(_ scanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in addedItems {
                if case .barcode(let barcode) = item, let text = barcode.payloadStringValue,
                   (try? QuotaPair(code: text)) != nil {
                    scanner.stopScanning()
                    finish(.success(text))
                    return
                }
            }
        }
    }
}

struct FolderEditor: View {
    @EnvironmentObject private var studio: StudioModel
    @Environment(\.openURL) private var openURL
    @State private var editing: LaunchItem?
    @State private var name = ""
    var body: some View {
        Section("文件夹") {
            TextField("文件夹名称", text: $name)
            Button("保存名称") { studio.change { $0.folderName = name.trimmingCharacters(in: .whitespacesAndNewlines) } }
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || name == studio.board.prefs.folderName)
        }.onAppear { name = studio.board.prefs.folderName }
        Section {
            ForEach(studio.board.prefs.apps) { item in
                HStack {
                    Button { studio.launch(item, open: openURL) } label: {
                        HStack { AppBadge(item: item); Text(item.name).foregroundStyle(.primary) }
                    }
                    Spacer()
                    Button { editing = item } label: { Image(systemName: "pencil") }
                        .accessibilityLabel("编辑\(item.name)")
                }.buttonStyle(.borderless)
            }
            .onDelete { offsets in studio.change { $0.apps.remove(atOffsets: offsets) } }
            .onMove { offsets, destination in studio.change { $0.apps.move(fromOffsets: offsets, toOffset: destination) } }
            Button { editing = LaunchItem(name: "", address: "", symbol: "app.fill", tint: 3) } label: {
                Label("添加应用", systemImage: "plus")
            }
        } header: { HStack { Text("应用入口"); Spacer(); EditButton() } } footer: {
            Text("支持应用启动链接、通用链接和快捷指令。中号组件可直接点前 4 个入口，大号可点前 12 个。轻点小号组件会打开完整文件夹。")
        }
        .sheet(item: $editing) { item in
            LaunchEditor(item: item) { result in
                studio.change { prefs in
                    if let index = prefs.apps.firstIndex(where: { $0.id == result.id }) { prefs.apps[index] = result }
                    else { prefs.apps.append(result) }
                }
            }
        }
    }
}

struct LaunchEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var item: LaunchItem
    let save: (LaunchItem) -> Void
    @State private var shortcut = ""
    private let icons = ["app.fill", "map.fill", "music.note", "message.fill", "camera.fill", "book.fill", "square.3.layers.3d", "globe"]
    var body: some View {
        NavigationStack {
            Form {
                Section("入口") {
                    TextField("应用名称", text: $item.name)
                    TextField("URL Scheme 或 https:// 链接", text: $item.address)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                Section("通过快捷指令启动") {
                    TextField("已创建的快捷指令名称", text: $shortcut)
                    Button("使用这个快捷指令") {
                        var url = URLComponents(string: "shortcuts://run-shortcut")!
                        url.queryItems = [URLQueryItem(name: "name", value: shortcut)]
                        item.address = url.string ?? ""
                        if item.name.isEmpty { item.name = shortcut }
                        item.symbol = "square.3.layers.3d"
                    }.disabled(shortcut.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Section("图标") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4)) {
                        ForEach(icons, id: \.self) { icon in
                            Button { item.symbol = icon } label: {
                                Image(systemName: icon).frame(width: 36, height: 36)
                                    .background(icon == item.symbol ? Color.studioBlue.opacity(0.16) : .clear, in: Circle())
                            }.buttonStyle(.borderless).accessibilityLabel(icon)
                        }
                    }
                    Picker("图标颜色", selection: $item.tint) {
                        Text("绿").tag(0); Text("莓红").tag(1); Text("紫").tag(2); Text("蓝").tag(3)
                    }
                }
            }.navigationTitle("应用入口").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("保存") { save(item); dismiss() }
                            .disabled(item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || LaunchItem.destination(item.address) == nil)
                    }
                }
        }
    }
}
