import Foundation

enum MusicStyle: String, CaseIterable, Codable, Identifiable {
    case spectrum, colour, pulse
    var id: String { rawValue }
    var title: String {
        switch self {
        case .spectrum: return "Spectrum"
        case .colour: return "My colour"
        case .pulse: return "Pulse"
        }
    }
}

/// Builds 512-byte live frames ([index, R, G, B] per key) for the RAM-only per-key channel.
enum LiveFrames {
    typealias RGB = (r: UInt8, g: UInt8, b: UInt8)
    static let rows = 6
    static let bandCount = 16

    private static func scale(_ c: RGB, _ f: Double) -> RGB {
        let k = max(0, min(1, f))
        return (UInt8(Double(c.r) * k), UInt8(Double(c.g) * k), UInt8(Double(c.b) * k))
    }

    private static func frame(_ color: (KeyInfo) -> RGB) -> [UInt8] {
        Packet.liveFrame(KeyLayout.keys.map { key in
            let c = color(key)
            return (index: key.index, r: c.r, g: c.g, b: c.b)
        })
    }

    private static func base(_ s: LightingSettings) -> RGB {
        s.rainbow ? (255, 255, 255) : (UInt8(clamping: s.red), UInt8(clamping: s.green), UInt8(clamping: s.blue))
    }

    private static func brightness(_ s: LightingSettings) -> Double {
        max(0.2, Double(s.brightness) / 5)
    }

    /// Which spectrum band a key sits in, from its horizontal position.
    static func band(of key: KeyInfo) -> Int {
        let center = Double(key.x) + Double(key.w) / 2
        let span = Double(KeyLayout.maxX - KeyLayout.minX)
        let pos = (center - Double(KeyLayout.minX)) / max(1, span)
        return min(bandCount - 1, max(0, Int(pos * Double(bandCount))))
    }

    /// Equaliser bars: each band lights its keys from the bottom row up.
    static func music(levels: [Float], style: MusicStyle, lighting: LightingSettings) -> [UInt8] {
        let b = brightness(lighting)
        let mine = base(lighting)
        if style == .pulse {
            let bass = Double(levels.prefix(3).max() ?? 0)
            return frame { _ in scale(mine, b * (0.1 + 0.9 * bass)) }
        }
        return frame { key in
            let level = Double(levels.indices.contains(band(of: key)) ? levels[band(of: key)] : 0)
            let fromBottom = rows - 1 - key.row               // 0 = bottom row
            let height = level * Double(rows)
            guard Double(fromBottom) < height else { return (0, 0, 0) }
            let partial = min(1, height - Double(fromBottom))  // soften the top of each bar
            let color: RGB
            if style == .colour {
                color = mine
            } else {
                switch fromBottom {
                case 0, 1: color = (0, 255, 60)
                case 2, 3: color = (255, 210, 0)
                case 4: color = (255, 110, 0)
                default: color = (255, 0, 0)
                }
            }
            return scale(color, b * partial)
        }
    }

    /// Solid colour with the Caps Lock key white while Caps Lock is on.
    static func caps(on: Bool, lighting: LightingSettings) -> [UInt8] {
        let b = brightness(lighting)
        let mine = scale(base(lighting), b)
        return frame { key in
            key.code == 0x39 && on ? (255, 255, 255) : mine
        }
    }

    /// One colour per row, to check the channel and the key mapping.
    static func rowTest() -> [UInt8] {
        let colors: [RGB] = [(255, 0, 0), (255, 120, 0), (255, 230, 0), (0, 220, 60), (0, 90, 255), (170, 0, 255)]
        return frame { colors[min(max($0.row, 0), colors.count - 1)] }
    }
}
