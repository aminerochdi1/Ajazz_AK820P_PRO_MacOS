import Foundation

enum LightMode: String, CaseIterable, Codable, Identifiable {
    // Order matches firmware codes 0x00...0x13.
    case off, steady, singleOn, singleOff, glittering, falling, colourful, breath, spectrum, outward,
         scrolling, rolling, rotating, explode, launch, ripples, flowing, pulsating, tilt, shuttle

    var id: String { rawValue }

    var code: UInt8 { UInt8(Self.allCases.firstIndex(of: self)!) }

    var title: String {
        switch self {
        case .off: return "Off"
        case .steady: return "Static"
        case .singleOn: return "Single On"
        case .singleOff: return "Single Off"
        case .glittering: return "Glittering"
        case .falling: return "Falling"
        case .colourful: return "Colourful"
        case .breath: return "Breath"
        case .spectrum: return "Spectrum"
        case .outward: return "Outward"
        case .scrolling: return "Scrolling"
        case .rolling: return "Rolling"
        case .rotating: return "Rotating"
        case .explode: return "Explode"
        case .launch: return "Launch"
        case .ripples: return "Ripples"
        case .flowing: return "Flowing"
        case .pulsating: return "Pulsating"
        case .tilt: return "Tilt"
        case .shuttle: return "Shuttle"
        }
    }
}

enum LightDirection: String, CaseIterable, Codable, Identifiable {
    case left, down, up, right
    var id: String { rawValue }
    var code: UInt8 { UInt8(Self.allCases.firstIndex(of: self)!) }
    var title: String { rawValue.capitalized }
}

struct LightingSettings: Codable, Equatable {
    var mode: LightMode = .rolling
    var red: Int = 255
    var green: Int = 255
    var blue: Int = 255
    var rainbow: Bool = true
    var brightness: Int = 5
    var speed: Int = 3
    var direction: LightDirection = .left

    static let off: LightingSettings = {
        var s = LightingSettings()
        s.mode = .off
        return s
    }()
}

enum SleepTimer: Int, CaseIterable, Codable, Identifiable {
    case never = 0, one = 1, five = 2, thirty = 3
    var id: Int { rawValue }
    var code: UInt8 { UInt8(rawValue) }
    var title: String {
        switch self {
        case .never: return "Never"
        case .one: return "1 min"
        case .five: return "5 min"
        case .thirty: return "30 min"
        }
    }
}

struct Profile: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var lighting: LightingSettings
}

struct AppRule: Codable, Identifiable, Equatable {
    var id = UUID()
    var bundleID: String
    var appName: String
    var profileID: UUID
}

enum InfoKind: String, CaseIterable, Codable, Identifiable {
    case dashboard, system, nowPlaying, weather
    var id: String { rawValue }
    var title: String {
        switch self {
        case .dashboard: return "Dashboard"
        case .system: return "CPU and RAM"
        case .nowPlaying: return "Now playing"
        case .weather: return "Weather"
        }
    }
}
