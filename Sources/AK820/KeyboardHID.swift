import Foundation
import IOKit.hid

enum KeyboardError: LocalizedError {
    case notConnected
    case io(String, IOReturn)
    case timeout(String)
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .notConnected: return "Keyboard not connected by cable"
        case .io(let what, let r): return "\(what) failed (" + String(format: "0x%08x", UInt32(bitPattern: r)) + ")"
        case .timeout(let what): return "\(what) timed out"
        case .failed(let why): return why
        }
    }
}

/// Finds the AK820 Pro's two wired vendor interfaces and sends reports to them.
final class KeyboardHID {
    var onChange: ((Bool) -> Void)?
    /// (message, isError); called from whichever queue the I/O runs on.
    var onLog: ((String, Bool) -> Void)?

    private func hex(_ bytes: [UInt8], _ n: Int = 12) -> String {
        bytes.prefix(n).map { String(format: "%02x", $0) }.joined(separator: " ")
    }

    private let manager: IOHIDManager

    // Input reports from the 0xFF68 data interface: the keyboard answers each 4 KB chunk with one.
    private let inputBuffer = UnsafeMutablePointer<UInt8>.allocate(capacity: AK.reportSize)
    private let ackSignal = DispatchSemaphore(value: 0)
    private var lastAck = [UInt8]()
    private(set) var command: IOHIDDevice?
    private(set) var data: IOHIDDevice?
    private(set) var productID: Int?

    var isConnected: Bool { command != nil }

    init() {
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))

        var matches: [[String: Any]] = []
        for pid in AK.wiredProductIDs {
            for page in [AK.commandUsagePage, AK.dataUsagePage] {
                matches.append([
                    kIOHIDVendorIDKey: AK.vendorID,
                    kIOHIDProductIDKey: pid,
                    kIOHIDPrimaryUsagePageKey: page,
                ])
            }
        }
        IOHIDManagerSetDeviceMatchingMultiple(manager, matches as CFArray)

        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { context, _, _, device in
            guard let context else { return }
            Unmanaged<KeyboardHID>.fromOpaque(context).takeUnretainedValue().attach(device)
        }, context)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { context, _, _, device in
            guard let context else { return }
            Unmanaged<KeyboardHID>.fromOpaque(context).takeUnretainedValue().detach(device)
        }, context)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    }

    private func intProperty(_ device: IOHIDDevice, _ key: String) -> Int? {
        IOHIDDeviceGetProperty(device, key as CFString) as? Int
    }

    private func attach(_ device: IOHIDDevice) {
        guard IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else { return }
        switch intProperty(device, kIOHIDPrimaryUsagePageKey) {
        case AK.commandUsagePage: command = device
        case AK.dataUsagePage:
            data = device
            let context = Unmanaged.passUnretained(self).toOpaque()
            IOHIDDeviceRegisterInputReportCallback(device, inputBuffer, AK.reportSize, { context, _, _, _, _, report, length in
                guard let context else { return }
                Unmanaged<KeyboardHID>.fromOpaque(context).takeUnretainedValue()
                    .inputReport(Array(UnsafeBufferPointer(start: report, count: Int(length))))
            }, context)
        default: return
        }
        productID = intProperty(device, kIOHIDProductIDKey)
        onLog?(String(format: "USB interface 0x%04X attached (PID 0x%04X)",
                      intProperty(device, kIOHIDPrimaryUsagePageKey) ?? 0, productID ?? 0), false)
        onChange?(isConnected)
    }

    private func detach(_ device: IOHIDDevice) {
        if device === command { command = nil }
        if device === data { data = nil }
        onLog?("USB interface detached", false)
        onChange?(isConnected)
    }

    private func inputReport(_ bytes: [UInt8]) {
        lastAck = bytes
        ackSignal.signal()
    }

    /// Drop replies that arrived before the next request.
    private func drainAcks() {
        while ackSignal.wait(timeout: .now()) == .success {}
    }

    /// Wait for the keyboard's reply to a data chunk (the Windows driver waits up to 300 ms).
    private func waitForAck(timeout: TimeInterval) -> [UInt8]? {
        ackSignal.wait(timeout: .now() + timeout) == .success ? lastAck : nil
    }

    // MARK: Reports (call from a background queue)

    /// SET_FEATURE (report id 0, 64 bytes), 35 ms settle, then GET_FEATURE as handshake.
    func sendFeature(_ packet: [UInt8]) throws {
        guard let dev = command else { throw KeyboardError.notConnected }
        var buf = packet
        if buf.count < AK.reportSize { buf += [UInt8](repeating: 0, count: AK.reportSize - buf.count) }
        let r = buf.withUnsafeBufferPointer {
            IOHIDDeviceSetReport(dev, kIOHIDReportTypeFeature, 0, $0.baseAddress!, AK.reportSize)
        }
        guard r == kIOReturnSuccess else {
            onLog?("TX feature \(hex(buf)) failed", true)
            throw KeyboardError.io("Set feature", r)
        }
        onLog?("TX feature \(hex(buf))", false)
        usleep(AK.commandDelayMicros)
        var reply = [UInt8](repeating: 0, count: AK.reportSize)
        var length = CFIndex(AK.reportSize)
        _ = reply.withUnsafeMutableBufferPointer {
            IOHIDDeviceGetReport(dev, kIOHIDReportTypeFeature, 0, $0.baseAddress!, &length)
        }
    }

    /// 4096-byte output report on the 0xFF68 interface. The call is synchronous in IOKit,
    /// so it runs on its own thread with a watchdog.
    func sendOutput(_ chunk: [UInt8], timeout: TimeInterval) throws {
        guard let dev = data else { throw KeyboardError.notConnected }
        let done = DispatchSemaphore(value: 0)
        var result: IOReturn = kIOReturnError
        DispatchQueue.global(qos: .userInitiated).async {
            result = chunk.withUnsafeBufferPointer {
                IOHIDDeviceSetReport(dev, kIOHIDReportTypeOutput, 0, $0.baseAddress!, $0.count)
            }
            done.signal()
        }
        guard done.wait(timeout: .now() + timeout) == .success else {
            throw KeyboardError.timeout("Screen data write")
        }
        guard result == kIOReturnSuccess else { throw KeyboardError.io("Screen data write", result) }
    }

    // MARK: Live channel (fast path, mirrors the driver's fcn 0x44f0c0; not logged per frame)

    private func setFeature(_ dev: IOHIDDevice, _ bytes: ArraySlice<UInt8>) -> IOReturn {
        let buf = Array(bytes)
        return buf.withUnsafeBufferPointer {
            IOHIDDeviceSetReport(dev, kIOHIDReportTypeFeature, 0, $0.baseAddress!, buf.count)
        }
    }

    /// One control packet: send, 5 ms, read back; resend once if the reply's byte 3 is 0xFF (busy).
    private func sendFeatureFast(_ dev: IOHIDDevice, _ packet: [UInt8]) throws {
        for attempt in 0..<2 {
            let r = setFeature(dev, packet[0..<AK.reportSize])
            guard r == kIOReturnSuccess else { throw KeyboardError.io("Live packet", r) }
            usleep(5_000)
            var reply = [UInt8](repeating: 0, count: AK.reportSize)
            var length = CFIndex(AK.reportSize)
            let g = reply.withUnsafeMutableBufferPointer {
                IOHIDDeviceGetReport(dev, kIOHIDReportTypeFeature, 0, $0.baseAddress!, &length)
            }
            if g != kIOReturnSuccess || reply[3] != 0xFF || attempt == 1 { return }
        }
    }

    /// Show a full live frame: 04 20, 8 x 64-byte data reports 2 ms apart, 04 02.
    func sendLiveFrame(_ frame: [UInt8]) throws {
        guard let dev = command else { throw KeyboardError.notConnected }
        try sendFeatureFast(dev, Packet.liveStart)
        var offset = 0
        while offset < frame.count {
            let end = min(offset + AK.reportSize, frame.count)
            var chunk = Array(frame[offset..<end])
            if chunk.count < AK.reportSize { chunk += [UInt8](repeating: 0, count: AK.reportSize - chunk.count) }
            let r = setFeature(dev, chunk[0..<AK.reportSize])
            guard r == kIOReturnSuccess else { throw KeyboardError.io("Live data", r) }
            usleep(2_000)
            offset = end
        }
        try sendFeatureFast(dev, Packet.commit)
    }

    // MARK: Commands

    func transaction(_ packets: [[UInt8]]) throws {
        for p in packets { try sendFeature(p) }
    }

    func syncClock(_ date: Date = Date()) throws {
        try transaction([Packet.start, Packet.timePreamble, Packet.time(date), Packet.finish])
    }

    func setLighting(_ s: LightingSettings) throws {
        try transaction([Packet.start, Packet.modePreamble, Packet.lighting(s), Packet.finish])
    }

    func setSleep(_ t: SleepTimer) throws {
        try transaction([Packet.start, Packet.sleepPreamble, Packet.sleep(t)])
    }

    func uploadScreen(_ image: ScreenImage, slot: UInt8 = 1, progress: (Double) -> Void) throws {
        guard data != nil else { throw KeyboardError.notConnected }
        var missing: [Int] = []
        do {
            try sendFeature(Packet.screenStart)
            try sendFeature(Packet.screenPreamble(slot: slot, chunks: image.chunks))
            onLog?("TX screen data: \(image.chunks) x 4096 bytes, \(image.frameCount) frame(s)", false)
            for i in 0..<image.chunks {
                let chunk = Array(image.blob[(i * AK.screenChunk)..<((i + 1) * AK.screenChunk)])
                drainAcks()
                try sendOutput(chunk, timeout: 3)
                // Pace on the keyboard's reply: it writes each chunk to flash before taking the next.
                if let ack = waitForAck(timeout: 1.0) {
                    if i == 0 || i == image.chunks - 1 {
                        onLog?("RX chunk \(i + 1)/\(image.chunks) reply \(hex(ack, 8))", false)
                    }
                } else {
                    missing.append(i + 1)
                    usleep(300_000)   // no reply: give it the same 300 ms the Windows driver allows
                }
                progress(Double(i + 1) / Double(image.chunks))
            }
            if !missing.isEmpty {
                onLog?("No reply for \(missing.count) chunk(s): \(missing.prefix(20).map(String.init).joined(separator: ", "))", true)
            }
            usleep(200_000)
            try sendFeature(Packet.commit)
        } catch {
            try? sendFeature(Packet.commit)   // release the screen if the upload broke mid-way
            throw error
        }
        if !missing.isEmpty {
            throw KeyboardError.failed("Keyboard did not confirm \(missing.count) of \(image.chunks) chunks; see Activity")
        }
    }
}
