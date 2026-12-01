import Foundation
import Security
import CryptoKit

struct QuotaPair: Codable {
    let host: String
    let port: Int
    let pin: Data
    private(set) var token: String

    static func validToken(_ token: String) -> Bool {
        token.utf8.count == 43 && token.utf8.allSatisfy {
            (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 95
        }
    }
    func withReadToken(_ newToken: String) throws -> Self {
        guard Self.validToken(newToken) else { throw DuoError("电脑返回的配对凭据无效。") }
        var paired = self
        paired.token = newToken
        return paired
    }

    var source: String { "paired:" + pin.map { String(format: "%02x", $0) }.joined() }

    init(code: String) throws {
        let fields = code.trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: "|")
        guard fields.count == 5, fields[0] == "DUO1",
              let port = Int(fields[2]), (1024...65535).contains(port),
              let pin = Data(base64Encoded: fields[3]), pin.count == 32,
              Self.validToken(fields[4]) else { throw DuoError("请输入电脑端显示的完整 Duo 配对码。") }
        let parts = fields[1].components(separatedBy: ".")
        let octets = parts.compactMap { UInt8($0) }
        guard octets.count == 4, octets.map({ String($0) }) == parts,
              octets[0] == 10 || (octets[0] == 172 && (16...31).contains(octets[1])) ||
              (octets[0] == 192 && octets[1] == 168)
        else { throw DuoError("配对地址必须是电脑的局域网 IPv4 地址。") }
        self.host = fields[1]
        self.port = port
        self.pin = pin
        self.token = fields[4]
    }
}

enum QuotaVault {
    private static var query: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "Duo.QuotaLAN.v1",
         kSecAttrAccount: "paired-computer", kSecAttrSynchronizable: false,
         kSecAttrAccessGroup: Bundle.main.object(forInfoDictionaryKey: "DuoAppGroup") as! String]
    }
    static func load() throws -> QuotaPair {
        var request = query
        request[kSecReturnData] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { throw DuoError("请解锁 iPhone，或重新配对电脑。") }
        return try JSONDecoder().decode(QuotaPair.self, from: data)
    }
    static func save(_ pair: QuotaPair) throws {
        let values: [CFString: Any] = [kSecValueData: try JSONEncoder().encode(pair),
                                       kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        var status = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(values) { _, new in new } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw DuoError("无法保存到本机钥匙串，请检查 App Group 签名。") }
    }
    static func clear() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw DuoError("请解锁手机后再断开配对。") }
    }
}

private final class ComputerTrust: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    let pair: QuotaPair
    init(pair: QuotaPair) { self.pair = pair }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let peer = challenge.protectionSpace
        guard peer.authenticationMethod == NSURLAuthenticationMethodServerTrust,
              peer.host == pair.host, peer.port == pair.port, let trust = peer.serverTrust,
              SecTrustSetNetworkFetchAllowed(trust, false) == errSecSuccess,
              let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate], let leaf = chain.first,
              Data(SHA256.hash(data: SecCertificateCopyData(leaf) as Data)) == pair.pin,
              SecTrustSetPolicies(trust, SecPolicyCreateSSL(true, pair.host as CFString)) == errSecSuccess,
              SecTrustSetAnchorCertificates(trust, [leaf] as CFArray) == errSecSuccess,
              SecTrustSetAnchorCertificatesOnly(trust, true) == errSecSuccess,
              SecTrustEvaluateWithError(trust, nil)
        else { completionHandler(.cancelAuthenticationChallenge, nil); return }
        completionHandler(.useCredential, URLCredential(trust: trust))
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

final class QuotaConnection {
    private let pair: QuotaPair
    private let session: URLSession
    private var etag: String?

    init(_ pair: QuotaPair) {
        self.pair = pair
        let config = URLSessionConfiguration.ephemeral
        config.tlsMinimumSupportedProtocolVersion = .TLSv13
        config.allowsCellularAccess = false
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.connectionProxyDictionary = [:]
        config.timeoutIntervalForRequest = 6
        config.timeoutIntervalForResource = 8
        session = URLSession(configuration: config, delegate: ComputerTrust(pair: pair), delegateQueue: nil)
    }
    deinit { session.invalidateAndCancel() }

    func enroll() async throws -> QuotaPair {
        struct Grant: Decodable { let readToken: String }
        let (body, _) = try await request(enrolling: true)
        guard let body else { throw DuoError("未收到配对凭据。") }
        return try pair.withReadToken(JSONDecoder().decode(Grant.self, from: body).readToken)
    }
    func read() async throws -> QuotaFeed? {
        let (body, tag) = try await request(enrolling: false)
        guard let body else { return nil }
        let feed = try QuotaFeed.parse(body)
        etag = tag
        return feed
    }
    private func request(enrolling: Bool) async throws -> (Data?, String?) {
        var parts = URLComponents()
        parts.scheme = "https"; parts.host = pair.host; parts.port = pair.port
        parts.path = enrolling ? "/v1/pair" : "/v1/quota"
        guard let url = parts.url else { throw DuoError("电脑地址无效。") }
        var request = URLRequest(url: url)
        request.httpMethod = enrolling ? "POST" : "GET"
        request.setValue((enrolling ? "Pair " : "Bearer ") + pair.token, forHTTPHeaderField: "Authorization")
        if !enrolling { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }
        let (bytes, response) = try await session.bytes(for: request)
        defer { bytes.task.cancel() }
        guard let http = response as? HTTPURLResponse, http.url == url else { throw DuoError("电脑连接失败。") }
        if http.statusCode == 304 && etag != nil && !enrolling { return (nil, etag) }
        if enrolling && http.statusCode == 403 { throw DuoError("配对码已过期、已使用或无效，请重启电脑端桥接程序获取新码。") }
        let limit = enrolling ? 1024 : 256_000
        guard http.statusCode == 200, http.mimeType == "application/json",
              http.expectedContentLength <= Int64(limit) else { throw DuoError("电脑未能提供额度，请检查配对和采集状态。") }
        var data = Data()
        for try await byte in bytes {
            guard data.count < limit else { throw DuoError("额度数据超过大小限制。") }
            data.append(byte)
        }
        return (data, http.value(forHTTPHeaderField: "ETag"))
    }
}
