import AppKit
import Darwin
import SwiftUI

/// What the 128x128 info card shows.
enum InfoContent {
    /// Date and time at render time, connection, battery and Caps Lock.
    case dashboard(date: Date, connection: String, battery: Int?, capsLock: Bool)
    case system(cpu: Double, ram: Double)
    case nowPlaying(title: String, artist: String, artwork: NSImage?)
    case weather(city: String, temperature: Double, code: Int)
    case message(String)
}

// MARK: CPU and RAM

final class SystemStats {
    private var previous: host_cpu_load_info?

    /// CPU busy fraction since the previous call (since boot on the first call).
    func cpuUsage() -> Double {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        defer { previous = info }
        // cpu_ticks: user, system, idle, nice
        var user = Double(info.cpu_ticks.0), system = Double(info.cpu_ticks.1)
        var idle = Double(info.cpu_ticks.2), nice = Double(info.cpu_ticks.3)
        if let p = previous {
            user -= Double(p.cpu_ticks.0); system -= Double(p.cpu_ticks.1)
            idle -= Double(p.cpu_ticks.2); nice -= Double(p.cpu_ticks.3)
        }
        let total = user + system + idle + nice
        return total > 0 ? (user + system + nice) / total : 0
    }

    /// Used memory fraction (active + wired + compressed).
    func memoryUsage() -> Double {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        let pages = UInt64(stats.active_count) + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)
        let used = Double(pages) * Double(vm_kernel_page_size)
        return min(1, used / Double(ProcessInfo.processInfo.physicalMemory))
    }
}

// MARK: Now playing (Music or Spotify, through AppleScript)

enum NowPlaying {
    @MainActor
    static func fetch() async -> InfoContent {
        if isRunning("com.spotify.client"),
           let text = run(#"tell application "Spotify" to if player state is playing then return (name of current track) & linefeed & (artist of current track) & linefeed & (artwork url of current track)"#)?.stringValue {
            let parts = text.components(separatedBy: "\n")
            var artwork: NSImage?
            if parts.count > 2, let url = URL(string: parts[2]),
               let result = try? await URLSession.shared.data(from: url) {
                artwork = NSImage(data: result.0)
            }
            return .nowPlaying(title: parts.first ?? "", artist: parts.count > 1 ? parts[1] : "", artwork: artwork)
        }
        if isRunning("com.apple.Music"),
           let text = run(#"tell application "Music" to if player state is playing then return (name of current track) & linefeed & (artist of current track)"#)?.stringValue {
            let parts = text.components(separatedBy: "\n")
            let data = run(#"tell application "Music" to return raw data of artwork 1 of current track"#)?.data
                ?? run(#"tell application "Music" to return data of artwork 1 of current track"#)?.data
            return .nowPlaying(title: parts.first ?? "", artist: parts.count > 1 ? parts[1] : "",
                               artwork: data.flatMap { NSImage(data: $0) })
        }
        return .message("Nothing playing")
    }

    private static func isRunning(_ bundleID: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    private static func run(_ source: String) -> NSAppleEventDescriptor? {
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        return error == nil ? result : nil
    }
}

// MARK: Weather (Open-Meteo, no API key)

enum Weather {
    static func fetch(city: String) async throws -> InfoContent {
        var geo = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        geo.queryItems = [URLQueryItem(name: "name", value: city), URLQueryItem(name: "count", value: "1")]
        let (geoData, _) = try await URLSession.shared.data(from: geo.url!)
        guard let results = (try JSONSerialization.jsonObject(with: geoData) as? [String: Any])?["results"] as? [[String: Any]],
              let place = results.first,
              let lat = (place["latitude"] as? NSNumber)?.doubleValue,
              let lon = (place["longitude"] as? NSNumber)?.doubleValue else {
            throw KeyboardError.failed("City \"\(city)\" not found")
        }
        var forecast = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        forecast.queryItems = [
            URLQueryItem(name: "latitude", value: String(lat)),
            URLQueryItem(name: "longitude", value: String(lon)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code"),
        ]
        let (data, _) = try await URLSession.shared.data(from: forecast.url!)
        guard let current = (try JSONSerialization.jsonObject(with: data) as? [String: Any])?["current"] as? [String: Any],
              let temperature = (current["temperature_2m"] as? NSNumber)?.doubleValue else {
            throw KeyboardError.failed("Weather unavailable")
        }
        let code = (current["weather_code"] as? NSNumber)?.intValue ?? 0
        return .weather(city: place["name"] as? String ?? city, temperature: temperature, code: code)
    }

    /// WMO weather code to (SF Symbol, label).
    static func describe(_ code: Int) -> (String, String) {
        switch code {
        case 0: return ("sun.max.fill", "Clear")
        case 1, 2: return ("cloud.sun.fill", "Partly cloudy")
        case 3: return ("cloud.fill", "Cloudy")
        case 45, 48: return ("cloud.fog.fill", "Fog")
        case 51...57: return ("cloud.drizzle.fill", "Drizzle")
        case 61...67: return ("cloud.rain.fill", "Rain")
        case 71...77: return ("cloud.snow.fill", "Snow")
        case 80...82: return ("cloud.heavyrain.fill", "Showers")
        case 85, 86: return ("cloud.snow.fill", "Snow showers")
        case 95...99: return ("cloud.bolt.rain.fill", "Thunderstorm")
        default: return ("cloud.fill", "")
        }
    }
}

// MARK: 128 x 128 card

struct InfoCardView: View {
    let content: InfoContent

    var body: some View {
        ZStack {
            Color.black
            switch content {
            case .dashboard(let date, let connection, let battery, let caps):
                VStack(alignment: .leading, spacing: 4) {
                    Text(date, format: .dateTime.hour().minute())
                        .font(.system(size: 34, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    Text(date, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                    Spacer(minLength: 2)
                    HStack(spacing: 5) {
                        Image(systemName: connection == "USB" ? "cable.connector" : "dot.radiowaves.left.and.right")
                            .font(.system(size: 10))
                        Text(connection).font(.system(size: 11, weight: .semibold))
                        Spacer()
                        if let battery {
                            Text("\(battery)%")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(battery > 50 ? Color(hex: 0x34C759) : (battery > 20 ? Color(hex: 0xFFCC00) : Color(hex: 0xFF3B30)))
                        }
                    }
                    .foregroundStyle(.white)
                    Text("CAPS")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(caps ? Color.black : .white.opacity(0.4))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(caps ? Color.white : Color.white.opacity(0.1)))
                }
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            case .system(let cpu, let ram):
                VStack(alignment: .leading, spacing: 10) {
                    meter("CPU", cpu)
                    meter("RAM", ram)
                }
                .padding(12)
            case .nowPlaying(let title, let artist, let artwork):
                if let artwork {
                    Image(nsImage: artwork).resizable().scaledToFill().frame(width: 128, height: 128).clipped()
                }
                LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 1) {
                    Spacer()
                    if artwork == nil {
                        Image(systemName: "music.note").font(.system(size: 36)).foregroundStyle(.white)
                        Spacer()
                    }
                    Text(title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    Text(artist).font(.system(size: 10)).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                }
                .foregroundStyle(.white)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
            case .weather(let city, let temperature, let code):
                let (symbol, label) = Weather.describe(code)
                VStack(spacing: 2) {
                    Image(systemName: symbol)
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: 30))
                    Text("\(Int(temperature.rounded()))\u{00B0}")
                        .font(.system(size: 34, weight: .medium))
                        .foregroundStyle(.white)
                    Text(label).font(.system(size: 10)).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                    Text(city).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                }
                .padding(6)
            case .message(let text):
                Text(text)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .padding(10)
            }
        }
        .frame(width: 128, height: 128)
    }

    private func meter(_ label: String, _ value: Double) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(label).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                Spacer()
                Text("\(Int((value * 100).rounded()))%").font(.system(size: 22, weight: .medium)).foregroundStyle(.white)
            }
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.15))
                Capsule().fill(value > 0.85 ? Color(hex: 0xFF3B30) : (value > 0.6 ? Color(hex: 0xFFCC00) : Color(hex: 0x34C759)))
                    .frame(width: max(4, 104 * value))
            }
            .frame(height: 6)
        }
    }

    @MainActor
    static func render(_ content: InfoContent) -> CGImage? {
        let renderer = ImageRenderer(content: InfoCardView(content: content))
        renderer.scale = 1
        return renderer.cgImage
    }
}
