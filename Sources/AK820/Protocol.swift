import Foundation

/// AK820 Pro wired protocol. Sources: DeviceDriver.exe v1.0.0.5, TFTTimeSync.app,
/// gusleig/ajazz-ak820-pro-mac (MIT). All packets are 64 bytes, sent as unnumbered
/// (report id 0) reports on the vendor interfaces.
enum AK {
    static let vendorID = 0x0C45
    static let wiredProductIDs = [0x8009, 0x800A]
    static let commandUsagePage = 0xFF13   // feature reports
    static let dataUsagePage = 0xFF68      // 4096-byte output report (screen)
    static let reportSize = 64
    static let commandDelayMicros: UInt32 = 35_000

    static let screenSide = 128
    static let screenHeader = 256
    static let screenMaxFrames = 140
    static let screenChunk = 4096
}

enum Packet {
    static func control(_ command: UInt8, b2: UInt8 = 0, b8: UInt8 = 0, b9: UInt8 = 0) -> [UInt8] {
        var p = [UInt8](repeating: 0, count: AK.reportSize)
        p[0] = 0x04
        p[1] = command
        p[2] = b2
        p[8] = b8
        p[9] = b9
        return p
    }

    static let start = control(0x18, b8: 1)
    static let finish = control(0xF0, b8: 1)
    static let commit = control(0x02)
    static let timePreamble = control(0x28, b8: 1)
    static let sleepPreamble = control(0x17, b2: 1, b8: 1)
    static let modePreamble = control(0x13, b8: 1)
    static let screenStart = control(0x18)

    /// Live per-key colours (RAM only, never saved): 04 20 [8]=08, then 512 bytes, then commit 04 02.
    static let liveStart = control(0x20, b8: 8)
    static let liveFrameSize = 512

    /// Sequential [index, R, G, B] entries, up to 128 keys, zero-padded to 512 bytes.
    static func liveFrame(_ colors: [(index: Int, r: UInt8, g: UInt8, b: UInt8)]) -> [UInt8] {
        var p = [UInt8](repeating: 0, count: liveFrameSize)
        for (n, c) in colors.prefix(liveFrameSize / 4).enumerated() {
            p[n * 4] = UInt8(clamping: c.index)
            p[n * 4 + 1] = c.r
            p[n * 4 + 2] = c.g
            p[n * 4 + 3] = c.b
        }
        return p
    }

    static func screenPreamble(slot: UInt8, chunks: Int) -> [UInt8] {
        control(0x72, b2: slot, b8: UInt8(chunks & 0xFF), b9: UInt8((chunks >> 8) & 0xFF))
    }

    static func time(_ date: Date, calendar: Calendar = .current) -> [UInt8] {
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second, .weekday], from: date)
        var p = [UInt8](repeating: 0, count: AK.reportSize)
        p[0] = 0x00
        p[1] = 0x01
        p[2] = 0x5A
        p[3] = UInt8(((c.year ?? 2000) - 2000) & 0xFF)
        p[4] = UInt8(c.month ?? 1)
        p[5] = UInt8(c.day ?? 1)
        p[6] = UInt8(c.hour ?? 0)
        p[7] = UInt8(c.minute ?? 0)
        p[8] = UInt8(c.second ?? 0)
        p[10] = UInt8(((c.weekday ?? 2) + 5) % 7 + 1)   // 1 = Monday ... 7 = Sunday
        p[62] = 0xAA
        p[63] = 0x55
        return p
    }

    static func lighting(_ s: LightingSettings) -> [UInt8] {
        // The firmware has no literal off/static: off = single-on at brightness 0, static = breath at speed 0.
        var mode = s.mode
        var brightness = s.brightness
        var speed = s.speed
        if s.mode == .off { mode = .singleOn; brightness = 0; speed = 0 }
        if s.mode == .steady { mode = .breath; speed = 0 }

        var p = [UInt8](repeating: 0, count: AK.reportSize)
        p[0] = mode.code
        p[1] = UInt8(clamping: s.red)
        p[2] = UInt8(clamping: s.green)
        p[3] = UInt8(clamping: s.blue)
        p[8] = s.rainbow ? 1 : 0
        p[9] = UInt8(min(max(brightness, 0), 5))
        p[10] = UInt8(min(max(speed, 0), 5))
        p[11] = s.direction.code
        p[14] = 0x55
        p[15] = 0xAA
        return p
    }

    static func sleep(_ t: SleepTimer) -> [UInt8] {
        var p = [UInt8](repeating: 0, count: AK.reportSize)
        p[8] = t.code
        p[62] = 0xAA
        p[63] = 0x55
        return p
    }
}
