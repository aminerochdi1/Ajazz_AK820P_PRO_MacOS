import AppKit
import Foundation
import ServiceManagement
import UniformTypeIdentifiers
import UserNotifications

struct LogEntry: Identifiable {
    let id = UUID()
    let date: Date
    let text: String
    let isError: Bool
}

@MainActor
final class Keyboard: ObservableObject {
    static let shared = Keyboard()

    enum Link { case none, wired, bluetooth }

    // MARK: Live state
    @Published private(set) var link: Link = .none
    @Published private(set) var battery: Int?
    @Published private(set) var busy = false
    @Published private(set) var status = ""
    @Published private(set) var statusIsError = false
    @Published private(set) var lastSync: Date?
    @Published private(set) var log: [LogEntry] = []
    @Published private(set) var cameraInUse = false
    @Published private(set) var micInUse = false
    @Published private(set) var screen: ScreenImage?
    @Published private(set) var screenName = ""
    @Published private(set) var screenProgress: Double?
    @Published private(set) var infoPreview: NSImage?
    @Published private(set) var lastInfoUpdate: Date?
    @Published private(set) var lightsAreOff = false
    @Published private(set) var musicOn = false
    @Published private(set) var musicLevels: [Float] = []
    @Published private(set) var capsOn = false

    // MARK: Settings (persisted)
    @Published var lighting = LightingSettings() { didSet { save(lighting, "lighting") } }
    @Published var sleepTimer = SleepTimer.five { didSet { save(sleepTimer, "sleepTimer") } }
    @Published var profiles: [Profile] = [] { didSet { save(profiles, "profiles") } }
    @Published var rules: [AppRule] = [] { didSet { save(rules, "rules") } }

    @Published var autoSync = true { didSet { save(autoSync, "autoSync") } }
    @Published var syncAfterWake = true { didSet { save(syncAfterWake, "syncAfterWake") } }
    @Published var hourlySync = false { didSet { save(hourlySync, "hourlySync") } }

    @Published var lightsOffWhenLocked = false { didSet { save(lightsOffWhenLocked, "lightsOffWhenLocked"); refreshLighting() } }
    @Published var perAppProfiles = false {
        didSet { save(perAppProfiles, "perAppProfiles"); if !perAppProfiles { activeRuleProfile = nil }; refreshLighting() }
    }
    @Published var nightMode = false { didSet { save(nightMode, "nightMode"); refreshLighting() } }
    @Published var nightStartHour = 22 { didSet { save(nightStartHour, "nightStartHour"); refreshLighting() } }
    @Published var nightEndHour = 7 { didSet { save(nightEndHour, "nightEndHour"); refreshLighting() } }
    @Published var nightBrightness = 1 { didSet { save(nightBrightness, "nightBrightness"); refreshLighting() } }
    @Published var statusColours = false {
        didSet { save(statusColours, "statusColours"); pollMedia(); refreshLighting() }
    }

    @Published var lowBatteryAlert = true {
        didSet { save(lowBatteryAlert, "lowBatteryAlert"); if lowBatteryAlert { requestNotifications() } }
    }
    @Published var launchAtLogin = true { didSet { save(launchAtLogin, "launchAtLogin"); applyLoginItem() } }
    @Published var hotkeysEnabled = true { didSet { save(hotkeysEnabled, "hotkeysEnabled"); updateHotKeys() } }

    @Published var infoScreenEnabled = false { didSet { save(infoScreenEnabled, "infoScreenEnabled") } }
    @Published var infoKind = InfoKind.dashboard { didSet { save(infoKind, "infoKind") } }
    @Published var infoInterval = 10 { didSet { save(infoInterval, "infoInterval") } }
    @Published var weatherCity = "" { didSet { save(weatherCity, "weatherCity") } }

    enum ScreenMode: String, Codable { case image, info }
    @Published private(set) var screenMode = ScreenMode.image
    private var lastImagePath: String? { didSet { save(lastImagePath, "lastImagePath") } }

    @Published var musicStyle = MusicStyle.spectrum { didSet { save(musicStyle, "musicStyle") } }
    @Published var capsIndicator = false {
        didSet { save(capsIndicator, "capsIndicator"); capsIndicatorChanged() }
    }

    // MARK: Private
    private let hid = KeyboardHID()
    private let ble = BLEMonitor()
    private let hotKeys = HotKeys()
    private let stats = SystemStats()
    private let io = DispatchQueue(label: "ak820.io")
    private var wired = false
    private var bluetooth = false
    private var locked = false
    private var activeRuleProfile: UUID?
    private var lastApplied: LightingSettings?
    private var pendingRefresh = false
    private var alertedLowBattery = false
    private var profileCursor = 0
    private var statusToken = 0
    private var observers: [NSObjectProtocol] = []
    private var timers: [Timer] = []
    private var audio: AudioCapture?
    private var liveInFlight = false
    private var lastMeterUpdate = Date.distantPast

    private init() {
        lighting = load("lighting") ?? LightingSettings()
        sleepTimer = load("sleepTimer") ?? .five
        profiles = load("profiles") ?? []
        rules = load("rules") ?? []
        autoSync = load("autoSync") ?? true
        syncAfterWake = load("syncAfterWake") ?? true
        hourlySync = load("hourlySync") ?? false
        lightsOffWhenLocked = load("lightsOffWhenLocked") ?? false
        perAppProfiles = load("perAppProfiles") ?? false
        nightMode = load("nightMode") ?? false
        nightStartHour = load("nightStartHour") ?? 22
        nightEndHour = load("nightEndHour") ?? 7
        nightBrightness = load("nightBrightness") ?? 1
        statusColours = load("statusColours") ?? false
        lowBatteryAlert = load("lowBatteryAlert") ?? true
        let storedLogin: Bool? = load("launchAtLogin")
        launchAtLogin = storedLogin ?? true
        hotkeysEnabled = load("hotkeysEnabled") ?? true
        infoScreenEnabled = load("infoScreenEnabled") ?? false
        infoKind = load("infoKind") ?? .dashboard
        infoInterval = load("infoInterval") ?? 10
        weatherCity = load("weatherCity") ?? ""
        screenMode = load("screenMode") ?? .image
        musicStyle = load("musicStyle") ?? .spectrum
        capsIndicator = load("capsIndicator") ?? false
        if let path: String = load("lastImagePath"), let image = try? ScreenImage.load(URL(fileURLWithPath: path)) {
            lastImagePath = path
            screen = image
            screenName = (path as NSString).lastPathComponent
        }

        hid.onChange = { [weak self] connected in
            Task { @MainActor in self?.wiredChanged(connected) }
        }
        hid.onLog = { [weak self] text, isError in
            Task { @MainActor in self?.addLog(text, error: isError) }
        }
        ble.onUpdate = { [weak self] connected, level in
            Task { @MainActor in self?.bluetoothChanged(connected, level) }
        }
        hotKeys.onPress = { [weak self] id in
            Task { @MainActor in self?.hotKeyPressed(id) }
        }
        observeMac()
        startTimers()

        if storedLogin == nil { applyLoginItem() }   // on by default on first launch
        if lowBatteryAlert { requestNotifications() }
        updateHotKeys()
        addLog("App started")
    }

    // MARK: Status text

    var headline: String {
        switch link {
        case .wired: return "Connected."
        case .bluetooth: return "On Bluetooth."
        case .none: return "Not connected."
        }
    }

    var linkDescription: String {
        switch link {
        case .wired: return "USB cable. Ready to configure."
        case .bluetooth:
            return (battery.map { "Battery \($0)%. " } ?? "") + "Plug in the cable to change settings."
        case .none: return "Connect the keyboard with the USB cable and set the switch to wired."
        }
    }

    var isNight: Bool {
        let hour = Calendar.current.component(.hour, from: Date())
        if nightStartHour == nightEndHour { return false }
        return nightStartHour < nightEndHour
            ? (hour >= nightStartHour && hour < nightEndHour)
            : (hour >= nightStartHour || hour < nightEndHour)
    }

    private func report(_ text: String, error: Bool = false) {
        status = text
        statusIsError = error
        statusToken += 1
        let token = statusToken
        guard !error, !text.hasSuffix("...") else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            if self?.statusToken == token { self?.status = "" }
        }
    }

    func dismissStatus() { status = "" }

    // MARK: Activity log

    func addLog(_ text: String, error: Bool = false) {
        log.append(LogEntry(date: Date(), text: text, isError: error))
        if log.count > 2000 { log.removeFirst(log.count - 2000) }
    }

    func clearLog() { log.removeAll() }

    func exportLog() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.canCreateDirectories = true
        let stampFormatter = DateFormatter()
        stampFormatter.dateFormat = "yyyy-MM-dd HH-mm"
        panel.nameFieldStringValue = "AK820 log \(stampFormatter.string(from: Date())).txt"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let formatter = ISO8601DateFormatter()
        let text = log.map { "\(formatter.string(from: $0.date))\t\($0.isError ? "ERROR" : "info")\t\($0.text)" }
            .joined(separator: "\n")
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            report("Log saved to \(url.lastPathComponent).")
        } catch {
            report("Log export failed: \(error.localizedDescription)", error: true)
        }
    }

    // MARK: Connection

    private func updateLink() {
        link = wired ? .wired : (bluetooth ? .bluetooth : .none)
    }

    private func wiredChanged(_ connected: Bool) {
        let was = wired
        wired = connected
        updateLink()
        guard connected, !was else { return }
        addLog("Keyboard connected by cable")
        lastApplied = nil
        if capsIndicator {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.sendCapsFrame() }
        }
        if autoSync {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.syncClock(quiet: true) }
        }
    }

    private func bluetoothChanged(_ connected: Bool, _ level: Int?) {
        bluetooth = connected
        if let level {
            battery = level
            checkBattery(level)
        } else if !connected {
            battery = nil
        }
        updateLink()
    }

    // MARK: Command runner

    private func run(_ label: String, quiet: Bool = false, onSuccess: (() -> Void)? = nil,
                     _ work: @escaping (KeyboardHID) throws -> Void) {
        guard link == .wired else {
            if !quiet { report("Connect the USB cable and set the switch to wired.", error: true) }
            return
        }
        guard !busy else {
            if !quiet { report("Busy, try again in a moment.", error: true) }
            return
        }
        busy = true
        if !quiet { report("\(label)...") }
        addLog(label)
        let hid = self.hid
        io.async {
            let result = Result { try work(hid) }
            Task { @MainActor in
                self.busy = false
                switch result {
                case .success:
                    onSuccess?()
                    if !quiet { self.report("\(label): done.") }
                case .failure(let e):
                    self.addLog("\(label): \(e.localizedDescription)", error: true)
                    self.report("\(label): \(e.localizedDescription)", error: true)
                }
                if self.pendingRefresh {
                    self.pendingRefresh = false
                    self.refreshLighting()
                }
            }
        }
    }

    // MARK: Clock

    /// Sync to the Mac's current time, or set a specific date and time.
    func syncClock(to date: Date? = nil, quiet: Bool = false) {
        let label = date == nil ? "Clock sync" : "Set time"
        run(label, quiet: quiet, onSuccess: { [weak self] in self?.lastSync = Date() }) { hid in
            try hid.syncClock(date ?? Date())
        }
    }

    // MARK: Lighting

    /// The lighting the keyboard should show right now, after all overrides.
    func effectiveLighting() -> LightingSettings {
        if lightsAreOff { return .off }
        if locked && lightsOffWhenLocked { return .off }
        var s = lighting
        if let id = activeRuleProfile, let p = profiles.first(where: { $0.id == id }) { s = p.lighting }
        if statusColours {
            let inUse = cameraInUse || micInUse
            s.mode = .steady
            s.rainbow = false
            s.red = inUse ? 0 : 255
            s.green = inUse ? 255 : 0
            s.blue = 0
            if s.brightness == 0 { s.brightness = 5 }
        }
        if nightMode && isNight {
            if nightBrightness == 0 { return .off }
            s.brightness = min(s.brightness, nightBrightness)
        }
        return s
    }

    /// Send the effective lighting if it differs from what the keyboard already shows.
    func refreshLighting(force: Bool = false, label: String = "Lighting", quiet: Bool = true) {
        guard link == .wired else { return }
        if musicOn { return }                       // music owns the lights while it runs
        if capsIndicator && !lightsAreOff {         // the Caps indicator shows a live solid colour
            sendCapsFrame()
            return
        }
        let s = effectiveLighting()
        guard force || s != lastApplied else { return }
        if busy { pendingRefresh = true; return }
        run(label, quiet: quiet, onSuccess: { [weak self] in self?.lastApplied = s }) { try $0.setLighting(s) }
    }

    func applyLighting() {
        lightsAreOff = false
        activeRuleProfile = nil
        refreshLighting(force: true, label: "Lighting", quiet: false)
    }

    func lightsOff() {
        lightsAreOff = true
        refreshLighting(force: true, label: "Lights off", quiet: false)
    }

    func toggleLights() {
        lightsAreOff.toggle()
        refreshLighting(force: true, label: lightsAreOff ? "Lights off" : "Lights on", quiet: false)
    }

    func applySleep() {
        let t = sleepTimer
        run("Sleep timer") { try $0.setSleep(t) }
    }

    // MARK: Screen

    func chooseScreenImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url { loadScreenImage(url) }
    }

    func loadScreenImage(_ url: URL) {
        do {
            let image = try ScreenImage.load(url)
            screen = image
            screenName = url.lastPathComponent
            lastImagePath = url.path
            report("\(url.lastPathComponent): \(image.frameCount) frame(s) ready.")
        } catch {
            report(error.localizedDescription, error: true)
        }
    }

    func uploadScreen() {
        guard let image = screen else { return }
        upload(image, label: "Screen upload", quiet: false)
    }

    private func upload(_ image: ScreenImage, label: String, quiet: Bool) {
        screenProgress = 0
        run(label, quiet: quiet, onSuccess: { [weak self] in self?.screenProgress = nil }) { hid in
            try hid.uploadScreen(image) { value in
                Task { @MainActor in self.screenProgress = value }
            }
        }
    }

    // MARK: Info screen

    /// Build the info card; upload it if `send` and the cable is connected.
    func updateInfoScreen(send: Bool) {
        let kind = infoKind
        let city = weatherCity.trimmingCharacters(in: .whitespaces)
        Task { @MainActor in
            let content: InfoContent
            switch kind {
            case .dashboard:
                let connection = link == .wired ? "USB" : (link == .bluetooth ? "Bluetooth" : "Offline")
                content = .dashboard(date: Date(), connection: connection, battery: battery,
                                     capsLock: NSEvent.modifierFlags.contains(.capsLock))
            case .system:
                content = .system(cpu: stats.cpuUsage(), ram: stats.memoryUsage())
            case .nowPlaying:
                content = await NowPlaying.fetch()
            case .weather:
                if city.isEmpty {
                    content = .message("Set a city")
                } else {
                    do { content = try await Weather.fetch(city: city) }
                    catch {
                        addLog("Weather: \(error.localizedDescription)", error: true)
                        content = .message("Weather unavailable")
                    }
                }
            }
            guard let cg = InfoCardView.render(content),
                  let image = try? ScreenImage.make(from: [cg], delaysMS: [500]) else {
                addLog("Info screen: render failed", error: true)
                return
            }
            infoPreview = image.preview
            guard send else { return }
            lastInfoUpdate = Date()
            upload(image, label: "Info screen", quiet: true)
        }
    }

    // MARK: Screen mode (GIF or info screen)

    func setScreenMode(_ mode: ScreenMode) {
        screenMode = mode
        save(mode, "screenMode")
        switch mode {
        case .image:
            infoScreenEnabled = false
            if let image = screen { upload(image, label: "Screen GIF", quiet: false) }
            else { report("Choose an image or GIF first.", error: true) }
        case .info:
            infoScreenEnabled = true
            updateInfoScreen(send: true)
        }
    }

    // MARK: Live channel (RAM only)

    private func sendLive(_ frame: [UInt8]) {
        guard link == .wired, !liveInFlight else { return }
        liveInFlight = true
        let hid = self.hid
        io.async {
            let result = Result { try hid.sendLiveFrame(frame) }
            Task { @MainActor in
                self.liveInFlight = false
                if case .failure(let e) = result { self.addLog("Live: \(e.localizedDescription)", error: true) }
            }
        }
    }

    /// Leave live mode: show the Caps indicator frame or put the normal effect back.
    private func endLive() {
        if capsIndicator {
            sendCapsFrame()
        } else {
            lastApplied = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                self?.refreshLighting(force: true)
            }
        }
    }

    func testLiveChannel() {
        guard link == .wired else { report("Connect the USB cable and set the switch to wired.", error: true); return }
        addLog("Live test: one colour per row")
        report("Live test: each row should show a different colour for 3 seconds.")
        sendLive(LiveFrames.rowTest())
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self, !self.musicOn else { return }
            self.endLive()
        }
    }

    // MARK: Music

    func toggleMusic() {
        musicOn ? stopMusic() : startMusic()
    }

    func startMusic() {
        guard link == .wired else { report("Connect the USB cable and set the switch to wired.", error: true); return }
        let capture = AudioCapture(bandCount: LiveFrames.bandCount)
        capture.onLevels = { [weak self] levels in
            Task { @MainActor in self?.musicFrame(levels) }
        }
        capture.onStop = { [weak self] error in
            Task { @MainActor in
                self?.addLog("Audio capture stopped: \(error?.localizedDescription ?? "")", error: error != nil)
                self?.stopMusic()
            }
        }
        audio = capture
        musicOn = true
        addLog("Music mode on")
        Task { @MainActor in
            do {
                try await capture.start()
                report("Music mode on. Play something.")
            } catch {
                audio = nil
                musicOn = false
                addLog("Music mode: \(error.localizedDescription)", error: true)
                report("Music mode needs Screen Recording permission: System Settings > Privacy & Security > Screen Recording.", error: true)
            }
        }
    }

    func stopMusic() {
        guard musicOn else { return }
        audio?.stop()
        audio = nil
        musicOn = false
        musicLevels = []
        addLog("Music mode off")
        endLive()
    }

    private func musicFrame(_ levels: [Float]) {
        guard musicOn else { return }
        if Date().timeIntervalSince(lastMeterUpdate) > 0.05 {
            musicLevels = levels
            lastMeterUpdate = Date()
        }
        if link != .wired { return }
        sendLive(LiveFrames.music(levels: levels, style: musicStyle, lighting: effectiveLighting()))
    }

    // MARK: Caps Lock indicator

    private func pollCaps() {
        let on = NSEvent.modifierFlags.contains(.capsLock)
        guard on != capsOn else { return }
        capsOn = on
        if capsIndicator && !musicOn { sendCapsFrame() }
    }

    private func sendCapsFrame() {
        guard capsIndicator, !musicOn, link == .wired else { return }
        if lightsAreOff || (locked && lightsOffWhenLocked) {
            sendLive(Packet.liveFrame([]))
            return
        }
        sendLive(LiveFrames.caps(on: capsOn, lighting: effectiveLighting()))
    }

    private func capsIndicatorChanged() {
        if capsIndicator {
            capsOn = NSEvent.modifierFlags.contains(.capsLock)
            sendCapsFrame()
        } else if !musicOn {
            lastApplied = nil
            refreshLighting(force: true)
        }
    }

    // MARK: Profiles

    func saveProfile(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        profiles.append(Profile(name: trimmed, lighting: lighting))
    }

    func applyProfile(_ p: Profile) {
        lighting = p.lighting
        applyLighting()
    }

    func nextProfile() {
        guard !profiles.isEmpty else { report("No profiles saved yet.", error: true); return }
        profileCursor = (profileCursor + 1) % profiles.count
        applyProfile(profiles[profileCursor])
    }

    func deleteProfile(_ p: Profile) {
        profiles.removeAll { $0.id == p.id }
        rules.removeAll { $0.profileID == p.id }
    }

    private struct ProfileFile: Codable {
        var format = "ak820-profiles"
        var version = 1
        var profiles: [Profile]
    }

    /// Save profiles to a JSON file at a location the user picks. Pass one profile to export only that one.
    func exportProfiles(_ only: Profile? = nil) {
        let list = only.map { [$0] } ?? profiles
        guard !list.isEmpty else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = (only?.name ?? "AK820 Profiles") + ".json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(ProfileFile(profiles: list)).write(to: url, options: .atomic)
            report("Saved \(list.count) profile(s) to \(url.lastPathComponent).")
        } catch {
            report("Export failed: \(error.localizedDescription)", error: true)
        }
    }

    /// Load profiles from one or more JSON files. Profiles already present (same id) are skipped.
    func importProfiles() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        var added = 0
        for url in panel.urls {
            guard let data = try? Data(contentsOf: url) else { continue }
            let decoder = JSONDecoder()
            let incoming = (try? decoder.decode(ProfileFile.self, from: data).profiles)
                ?? (try? decoder.decode([Profile].self, from: data))
                ?? (try? decoder.decode(Profile.self, from: data)).map { [$0] }
                ?? []
            for p in incoming where !profiles.contains(where: { $0.id == p.id }) {
                profiles.append(p)
                added += 1
            }
        }
        if added > 0 { report("Imported \(added) profile(s).") }
        else { report("No new profiles found in the selected file(s).", error: true) }
    }

    var runningApps: [NSRunningApplication] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != Bundle.main.bundleIdentifier }
            .sorted { ($0.localizedName ?? "") < ($1.localizedName ?? "") }
    }

    func addRule(for app: NSRunningApplication) {
        guard let id = app.bundleIdentifier, let first = profiles.first,
              !rules.contains(where: { $0.bundleID == id }) else { return }
        rules.append(AppRule(bundleID: id, appName: app.localizedName ?? id, profileID: first.id))
    }

    func removeRule(_ r: AppRule) { rules.removeAll { $0.id == r.id } }

    // MARK: Battery alert

    private func requestNotifications() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    private func checkBattery(_ level: Int) {
        if level > 25 { alertedLowBattery = false }
        guard lowBatteryAlert, level <= 20, !alertedLowBattery else { return }
        alertedLowBattery = true
        addLog("Battery low: \(level)%")
        let content = UNMutableNotificationContent()
        content.title = "AK820 Pro battery low"
        content.body = "\(level)% left. Plug in the cable to charge."
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "ak820.lowBattery", content: content, trigger: nil))
    }

    // MARK: Launch at login

    private func applyLoginItem() {
        do {
            if launchAtLogin { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            addLog("Launch at login \(launchAtLogin ? "on" : "off")")
        } catch {
            addLog("Launch at login: \(error.localizedDescription)", error: true)
        }
    }

    // MARK: Hotkeys

    private func updateHotKeys() {
        if hotkeysEnabled { hotKeys.enable() } else { hotKeys.disable() }
    }

    private func hotKeyPressed(_ id: UInt32) {
        addLog("Hotkey \(HotKeys.all.first { $0.id == id }?.label ?? "?")")
        switch id {
        case 1: toggleLights()
        case 2: nextProfile()
        case 3: syncClock()
        case 4:
            nightMode.toggle()
            report("Night mode \(nightMode ? "on" : "off").")
        default: break
        }
    }

    // MARK: ak820:// URLs (Shortcuts "Open URLs", Terminal `open`)

    struct URLAction: Hashable {
        let url: String
        let action: String
        init(_ url: String, _ action: String) { self.url = url; self.action = action }
    }

    static let urlActions: [URLAction] = [
        URLAction("ak820://sync", "Sync the clock"),
        URLAction("ak820://lights/on", "Turn the lights on"),
        URLAction("ak820://lights/off", "Turn the lights off"),
        URLAction("ak820://lights/toggle", "Toggle the lights"),
        URLAction("ak820://profile/NAME", "Apply the profile called NAME"),
        URLAction("ak820://profile/next", "Apply the next profile"),
        URLAction("ak820://night/on", "Night mode on (also /off)"),
        URLAction("ak820://info", "Update the info screen now"),
    ]

    func handle(url: URL) {
        guard url.scheme == "ak820" else { return }
        let host = url.host ?? ""
        let arg = url.pathComponents.dropFirst().first ?? ""
        addLog("URL \(url.absoluteString)")
        switch (host, arg) {
        case ("sync", _): syncClock()
        case ("lights", "off"): lightsOff()
        case ("lights", "toggle"): toggleLights()
        case ("lights", _): applyLighting()
        case ("profile", "next"): nextProfile()
        case ("profile", let name):
            if let p = profiles.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
                applyProfile(p)
            } else {
                report("No profile named \(name).", error: true)
            }
        case ("night", "off"): nightMode = false
        case ("night", _): nightMode = true
        case ("info", _): updateInfoScreen(send: true)
        default: report("Unknown action \(url.absoluteString)", error: true)
        }
    }

    func copyToPasteboard(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        report("Copied \(text)")
    }

    // MARK: Mac events and timers

    private func observeMac() {
        let ws = NSWorkspace.shared.notificationCenter
        observers.append(ws.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                        object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let bundleID = app?.bundleIdentifier
            Task { @MainActor in self?.appActivated(bundleID) }
        })
        observers.append(ws.addObserver(forName: NSWorkspace.didWakeNotification,
                                        object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.macWoke() }
        })
        observers.append(ws.addObserver(forName: NSWorkspace.screensDidSleepNotification,
                                        object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.setLocked(true) }
        })
        observers.append(ws.addObserver(forName: NSWorkspace.screensDidWakeNotification,
                                        object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.setLocked(false) }
        })
        let dnc = DistributedNotificationCenter.default()
        observers.append(dnc.addObserver(forName: Notification.Name("com.apple.screenIsLocked"),
                                         object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.setLocked(true) }
        })
        observers.append(dnc.addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"),
                                         object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.setLocked(false) }
        })
    }

    private func startTimers() {
        // Every 2 s: camera / mic state for status colours.
        timers.append(Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.pollMedia() }
        })
        // Every 0.25 s: Caps Lock state for the Caps indicator.
        timers.append(Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.pollCaps() }
        })
        // Every minute: night-mode boundaries and the info screen.
        timers.append(Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.minuteTick() }
        })
        // Every hour: optional clock re-sync.
        timers.append(Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.hourlySync, self.link == .wired else { return }
                self.syncClock(quiet: true)
            }
        })
    }

    private func pollMedia() {
        guard statusColours else { return }
        let camera = MediaMonitor.cameraInUse()
        let mic = MediaMonitor.micInUse()
        guard camera != cameraInUse || mic != micInUse else { return }
        cameraInUse = camera
        micInUse = mic
        addLog("Camera \(camera ? "in use" : "idle"), mic \(mic ? "in use" : "idle")")
        refreshLighting()
    }

    private func minuteTick() {
        if nightMode { refreshLighting() }
        guard screenMode == .info, infoScreenEnabled, link == .wired, !busy else { return }
        let due = lastInfoUpdate.map { Date().timeIntervalSince($0) >= Double(infoInterval * 60) } ?? true
        if due { updateInfoScreen(send: true) }
    }

    private func appActivated(_ bundleID: String?) {
        guard perAppProfiles else { return }
        let match = bundleID.flatMap { id in rules.first(where: { $0.bundleID == id }) }
        let profileID = match.flatMap { r in profiles.first(where: { $0.id == r.profileID })?.id }
        guard profileID != activeRuleProfile else { return }
        activeRuleProfile = profileID
        refreshLighting()
    }

    private func macWoke() {
        guard syncAfterWake, link == .wired else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in self?.syncClock(quiet: true) }
    }

    private func setLocked(_ value: Bool) {
        guard locked != value else { return }
        locked = value
        if lightsOffWhenLocked { refreshLighting() }
    }

    // MARK: Persistence

    private func save<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { UserDefaults.standard.set(data, forKey: key) }
    }

    private func load<T: Decodable>(_ key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
