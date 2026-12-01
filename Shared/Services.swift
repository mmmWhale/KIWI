import Foundation
import Darwin

enum RemoteData {
    private static func get(_ url: URL, maximumBytes: Int = 256_000) async throws -> Data {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              response.url?.scheme?.lowercased() == "https" else { throw DuoError("服务暂时不可用，请检查地址后重试。") }
        guard response.expectedContentLength <= maximumBytes else { throw DuoError("响应文件过大。") }
        var data = Data()
        for try await byte in bytes {
            guard data.count < maximumBytes else { throw DuoError("响应文件过大。") }
            data.append(byte)
        }
        return data
    }

    static func cities(_ name: String) async throws -> [City] {
        var url = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        url.queryItems = [URLQueryItem(name: "name", value: name),
                          URLQueryItem(name: "count", value: "8"),
                          URLQueryItem(name: "language", value: "zh")]
        struct Result: Decodable {
            struct Match: Decodable {
                let name: String; let admin1: String?; let country: String?
                let latitude: Double; let longitude: Double
            }
            let results: [Match]?
        }
        let data = try await get(url.url!)
        let matches = try JSONDecoder().decode(Result.self, from: data).results ?? []
        return matches.map { m in
            let parts = [m.name, m.admin1, m.country].compactMap { $0 }
            var seen = Set<String>()
            return City(name: parts.filter { seen.insert($0).inserted }.joined(separator: " · "),
                        latitude: m.latitude, longitude: m.longitude)
        }
    }
    static func weather(_ city: City) async throws -> WeatherReading {
        var url = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        url.queryItems = [URLQueryItem(name: "latitude", value: String(city.latitude)),
                          URLQueryItem(name: "longitude", value: String(city.longitude)),
                          URLQueryItem(name: "current", value: "temperature_2m,weather_code,is_day"),
                          URLQueryItem(name: "timeformat", value: "unixtime")]
        struct Response: Decodable {
            struct Current: Decodable {
                let time: Double; let temperature_2m: Double; let weather_code: Int; let is_day: Int
            }
            let current: Current
        }
        let data = try await get(url.url!)
        let current = try JSONDecoder().decode(Response.self, from: data).current
        return WeatherReading(city: city, time: Date(timeIntervalSince1970: current.time),
                              temperature: current.temperature_2m, code: current.weather_code, isDay: current.is_day == 1)
    }
}

struct SystemSampler {
    private var previous: [UInt32]?
    mutating func sample() -> SystemReading {
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        var load = host_cpu_load_info()
        var loadCount = mach_msg_type_number_t(MemoryLayout.size(ofValue: load) / MemoryLayout<integer_t>.size)
        let cpuOK = withUnsafeMutablePointer(to: &load) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(loadCount)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &loadCount) == KERN_SUCCESS
            }
        }
        var cpu: Double?
        if cpuOK {
            let t = load.cpu_ticks
            let ticks = [t.0, t.1, t.2, t.3]
            if let previous {
                let deltas = zip(ticks, previous).map { UInt64($0.0 &- $0.1) }
                let total = deltas.reduce(0, +)
                if total > 0 { cpu = 1 - Double(deltas[Int(CPU_STATE_IDLE)]) / Double(total) }
            }
            previous = ticks
        }
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: stats) / MemoryLayout<integer_t>.size)
        let vmOK = withUnsafeMutablePointer(to: &stats) { p in
            p.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count) == KERN_SUCCESS
            }
        }
        let total = ProcessInfo.processInfo.physicalMemory
        let pages = UInt64(stats.active_count) + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)
        var pageSize: vm_size_t = 0
        let sizeOK = host_page_size(host, &pageSize) == KERN_SUCCESS
        let memory = vmOK && sizeOK && total > 0 ? min(1, Double(pages) * Double(pageSize) / Double(total)) : nil
        return SystemReading(time: Date(), cpu: cpu, memory: memory, totalBytes: total)
    }
}
