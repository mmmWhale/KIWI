import SwiftUI
import WebKit

public struct ProviderAuthSheet: View {
    @Bindable var model: DuoAppModel
    let provider: AIProvider
    @Environment(\.dismiss) private var dismiss

    @State private var mode: ProviderAuthMode = .webSession
    @State private var accessToken: String = ""
    @State private var refreshToken: String = ""
    @State private var accountId: String = ""
    @State private var cookieHeader: String = ""
    @State private var showEmbeddedLoginWebView: Bool = false
    @State private var statusNote: String?

    public init(model: DuoAppModel, provider: AIProvider) {
        self.model = model
        self.provider = provider
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section("数据源模式 (\(provider.displayName))") {
                    Picker("接入方式", selection: $mode) {
                        ForEach(ProviderAuthMode.allCases, id: \.self) { m in
                            Text(m.title).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                if mode == .webSession {
                    Section("内置网页登录态提取 (推荐 iOS 直连)") {
                        Button {
                            showEmbeddedLoginWebView = true
                        } label: {
                            Label("打开 \(provider.displayName) 登录页并自动提取会话", systemImage: "globe.badge.chevron.backward")
                        }

                        TextField("或粘贴 Cookie Header (如 sessionKey=... / __Secure-1PSID=...)", text: $cookieHeader, axis: .vertical)
                            .lineLimit(2...4)
                            .font(.system(size: 12, design: .monospaced))

                        if provider == .claude {
                            TextField("可选: Organization UUID (留空将自动解析)", text: $accountId)
                                .font(.system(size: 12, design: .monospaced))
                        }
                    }
                } else if mode == .oauthToken {
                    Section("OAuth / CLI Bearer Token 直连") {
                        SecureField("Access Token (Bearer ...)", text: $accessToken)
                            .font(.system(size: 12, design: .monospaced))

                        SecureField("可选: Refresh Token (自动续期)", text: $refreshToken)
                            .font(.system(size: 12, design: .monospaced))

                        TextField(accountFieldPlaceholder, text: $accountId)
                            .font(.system(size: 12, design: .monospaced))
                    }
                } else {
                    Section("演示数据说明") {
                        Text("演示模式使用逼真的 5h 滚动窗口与 7d 周额度样本数据，便于在未登录时直接调试 iPhone Duo 内外屏点阵组件样式。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                if let statusNote {
                    Section {
                        Text(statusNote)
                            .font(.footnote)
                            .foregroundStyle(.green)
                    }
                }
            }
            .navigationTitle("\(provider.displayName) 授权配置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Both buttons use symbol + title so iPhone Duo places them cleanly in the vertical rail
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消", systemImage: "xmark") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存同步", systemImage: "checkmark") {
                        Task {
                            let cred = ProviderCredential(
                                provider: provider,
                                mode: mode,
                                accessToken: accessToken.isEmpty ? nil : accessToken,
                                refreshToken: refreshToken.isEmpty ? nil : refreshToken,
                                accountId: accountId.isEmpty ? nil : accountId,
                                cookieHeader: cookieHeader.isEmpty ? nil : cookieHeader,
                                updatedAt: .now
                            )
                            await model.saveCredential(cred)
                            dismiss()
                        }
                    }
                }
            }
            .onAppear {
                let existing = model.credentials[provider] ?? SharedKeychainStore.loadCredential(for: provider)
                mode = existing.mode
                accessToken = existing.accessToken ?? ""
                refreshToken = existing.refreshToken ?? ""
                accountId = existing.accountId ?? ""
                cookieHeader = existing.cookieHeader ?? ""
            }
            .sheet(isPresented: $showEmbeddedLoginWebView) {
                EmbeddedSessionHarvesterSheet(provider: provider) { harvestedCookie in
                    cookieHeader = harvestedCookie
                    statusNote = "已从内置浏览器捕获 \(provider.displayName) 会话 Cookie，点击右上角保存即可直连拉取。"
                }
            }
        }
    }

    private var accountFieldPlaceholder: String {
        switch provider {
        case .codex: return "可选: ChatGPT-Account-Id"
        case .gemini: return "可选: GCP Quota Project ID"
        case .claude: return "可选: Organization UUID"
        }
    }
}

// MARK: - Built-in WKWebView Cookie Harvester

struct EmbeddedSessionHarvesterSheet: View {
    let provider: AIProvider
    let onHarvest: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var webStore = WKWebsiteDataStore.default()

    var body: some View {
        NavigationStack {
            ProviderLoginWebView(url: provider.loginURL, dataStore: webStore)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle("登录 \(provider.displayName)")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("关闭", systemImage: "xmark") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("提取登录态", systemImage: "key.fill") {
                            extractCookies()
                        }
                    }
                }
        }
    }

    private func extractCookies() {
        webStore.httpCookieStore.getAllCookies { cookies in
            let hostFragment: String = {
                switch provider {
                case .codex: return "chatgpt.com"
                case .gemini: return "google.com"
                case .claude: return "claude.ai"
                }
            }()
            let matched = cookies.filter { $0.domain.contains(hostFragment) }
            let header = matched.map { "\($0.name)=\($0.value)" }.joined(separator: "; ")
            Task { @MainActor in
                if !header.isEmpty {
                    onHarvest(header)
                }
                dismiss()
            }
        }
    }
}

struct ProviderLoginWebView: UIViewRepresentable {
    let url: URL
    let dataStore: WKWebsiteDataStore

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = dataStore
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
