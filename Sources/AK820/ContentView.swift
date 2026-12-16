import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum NavSection: String, CaseIterable, Identifiable {
    case clock = "Clock", lighting = "Lighting", live = "Live", screen = "Screen", sleep = "Sleep", profiles = "Profiles",
         automation = "Automation", general = "General", activity = "Activity"
    var id: String { rawValue }
}

/// Reports each section's top edge relative to the visible scroll area.
struct SectionOffsetKey: PreferenceKey {
    static let defaultValue: [NavSection: CGFloat] = [:]
    static func reduce(value: inout [NavSection: CGFloat], nextValue: () -> [NavSection: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

extension View {
    func navSection(_ s: NavSection) -> some View {
        id(s).background(GeometryReader { g in
            Color.clear.preference(key: SectionOffsetKey.self, value: [s: g.frame(in: .named("scroll")).minY])
        })
    }
}

struct ContentView: View {
    @EnvironmentObject var kb: Keyboard
    @State private var active: NavSection?
    @State private var jumping = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    HeroPanel()
                    ClockSection().navSection(.clock)
                    LightingSection().navSection(.lighting)
                    LiveSection().navSection(.live)
                    ScreenSection().navSection(.screen)
                    SleepSection().navSection(.sleep)
                    ProfilesSection().navSection(.profiles)
                    AutomationSection().navSection(.automation)
                    GeneralSection().navSection(.general)
                    ActivitySection().navSection(.activity)
                    Footer()
                }
            }
            .coordinateSpace(name: "scroll")
            .onPreferenceChange(SectionOffsetKey.self) { offsets in
                guard !jumping else { return }
                // Active = the last section whose top has scrolled up to just below the nav bar.
                let passed = offsets.filter { $0.value <= 140 }
                let current = passed.max(by: { $0.value < $1.value })?.key
                if current != active { active = current }
            }
            .overlay(alignment: .top) {
                FloatingNav(active: active) { section in
                    active = section
                    jumping = true
                    withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo(section, anchor: .top) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { jumping = false }
                }
                .padding(.top, 14)
            }
            .overlay(alignment: .bottom) {
                StatusPill()
                    .padding(.bottom, 20)
                    .animation(.easeInOut(duration: 0.25), value: kb.status)
            }
        }
        .background(Theme.void)
        .foregroundStyle(Theme.bone)
        .tint(Theme.ash)
        .preferredColorScheme(.dark)
    }
}

// MARK: Floating nav

struct FloatingNav: View {
    @EnvironmentObject var kb: Keyboard
    let active: NavSection?
    let go: (NavSection) -> Void

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "keyboard")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.snow)
                .padding(.horizontal, 10)
            ForEach(NavSection.allCases) { s in
                Button { go(s) } label: {
                    Text(s.rawValue)
                        .font(.system(size: 13, weight: .medium))
                        .tracking(0.33)
                        .foregroundStyle(active == s ? Theme.graphite : Theme.snow.opacity(0.85))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(active == s ? Theme.snow : Color.clear))
                        .contentShape(Capsule())
                        .animation(.easeInOut(duration: 0.2), value: active)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: Theme.navRadius, style: .continuous))
        .background(Theme.graphite.opacity(0.7), in: RoundedRectangle(cornerRadius: Theme.navRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.navRadius, style: .continuous)
            .strokeBorder(Theme.hairline.opacity(0.18), lineWidth: 1))
    }
}

// MARK: Status pill

struct StatusPill: View {
    @EnvironmentObject var kb: Keyboard

    var body: some View {
        if !kb.status.isEmpty {
            Button { kb.dismissStatus() } label: {
                HStack(spacing: 8) {
                    Image(systemName: kb.statusIsError ? "exclamationmark.circle"
                                                       : (kb.busy ? "arrow.triangle.2.circlepath" : "sparkle"))
                        .foregroundStyle(kb.statusIsError ? Theme.amber : Theme.snow)
                    Text(kb.status)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(kb.statusIsError ? Theme.amber : Theme.bone)
                        .lineLimit(1)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Theme.graphite, in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.hairline.opacity(0.25), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

// MARK: Hero

struct HeroPanel: View {
    @EnvironmentObject var kb: Keyboard

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.heroGradient
            LinearGradient(colors: [.clear, Theme.void], startPoint: .center, endPoint: .bottom)
            HStack(alignment: .center, spacing: 32) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("AJAZZ AK820 Pro")
                        .font(.system(size: 15, weight: .medium))
                        .tracking(0.33)
                        .foregroundStyle(Theme.snow.opacity(0.85))
                    Text(kb.headline)
                        .font(.system(size: 60, weight: .medium))
                        .tracking(-2.1)
                        .foregroundStyle(Theme.snow)
                    VStack(alignment: .leading, spacing: 10) {
                        FeatureRow(text: kb.linkDescription)
                        if kb.link == .wired { FeatureRow(text: "Clock, lighting, sleep and screen available.") }
                    }
                    HStack(spacing: 10) {
                        Button("Sync clock") { kb.syncClock() }
                            .buttonStyle(PillButtonStyle())
                        Button { kb.toggleLights() } label: {
                            Label(kb.lightsAreOff ? "Lights on" : "Lights off",
                                  systemImage: kb.lightsAreOff ? "lightbulb" : "lightbulb.slash")
                        }
                        .buttonStyle(PillButtonStyle(kind: .ghost))
                    }
                    .disabled(kb.link != .wired || kb.busy)
                    .padding(.top, 6)
                }
                Spacer(minLength: 0)
                BatteryRing(level: kb.battery)
            }
            .frame(maxWidth: Theme.pageWidth)
            .padding(.horizontal, 48)
            .padding(.top, 110)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity)
    }
}

struct FeatureRow: View {
    let text: String

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Theme.snow)
                .frame(width: 8, height: 8)
            Text(text)
                .font(.system(size: 16))
                .foregroundStyle(Theme.bone)
        }
    }
}

/// Battery ring: green above 50 %, yellow 21-50 %, red 20 % and below.
/// The level comes from Bluetooth; over the cable it is unknown and the ring stays empty.
struct BatteryRing: View {
    let level: Int?
    var size: CGFloat = 140
    var lineWidth: CGFloat = 10

    static func color(for level: Int) -> Color {
        if level > 50 { return Color(hex: 0x34C759) }
        if level > 20 { return Color(hex: 0xFFCC00) }
        return Color(hex: 0xFF3B30)
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(Theme.void.opacity(0.35))
            Circle()
                .stroke(Theme.snow.opacity(0.15), lineWidth: lineWidth)
            if let level {
                Circle()
                    .trim(from: 0, to: CGFloat(min(max(level, 0), 100)) / 100)
                    .stroke(Self.color(for: level), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.6), value: level)
            }
            VStack(spacing: 2) {
                Text(level.map { "\($0)%" } ?? "--")
                    .font(.system(size: size * 0.21, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.snow)
                Text("Battery")
                    .font(.system(size: 12, weight: .medium))
                    .tracking(0.33)
                    .foregroundStyle(Theme.snow.opacity(0.7))
            }
        }
        .frame(width: size, height: size)
        .help(level == nil ? "Battery level is read over Bluetooth" : "Keyboard battery")
    }
}

// MARK: Clock

struct ClockSection: View {
    @EnvironmentObject var kb: Keyboard
    @State private var customDate = Date()

    var body: some View {
        Band {
            SectionHeader(title: "Clock", subtitle: "The keyboard screen shows the time. Keep it in sync with your Mac.")
            Card {
                HStack(alignment: .center, spacing: 24) {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(context.date, format: .dateTime.hour().minute().second())
                                .font(.system(size: 48, weight: .medium))
                                .tracking(-1.68)
                                .monospacedDigit()
                                .foregroundStyle(Theme.snow)
                            Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide).year())
                                .font(.system(size: 14))
                                .foregroundStyle(Theme.ash)
                        }
                    }
                    Spacer(minLength: 16)
                    VStack(alignment: .trailing, spacing: 8) {
                        Button("Sync now") { kb.syncClock() }
                            .buttonStyle(PillButtonStyle())
                            .disabled(kb.link != .wired || kb.busy)
                        Text(lastSyncText)
                            .font(.system(size: 13))
                            .foregroundStyle(Theme.slate)
                    }
                }

                Rectangle().fill(Theme.violetWash).frame(height: 1)

                FieldLabel(text: "Set a specific time")
                HStack(spacing: 12) {
                    DatePicker("", selection: $customDate, displayedComponents: [.date, .hourAndMinute])
                        .labelsHidden()
                        .datePickerStyle(.field)
                        .fixedSize()
                    Button("Set this time") { kb.syncClock(to: customDate) }
                        .buttonStyle(PillButtonStyle(kind: .ghost))
                        .disabled(kb.link != .wired || kb.busy)
                    Button("Now") { customDate = Date() }
                        .buttonStyle(LinkButtonStyle())
                }

                Rectangle().fill(Theme.violetWash).frame(height: 1)

                ToggleRow(number: 1, title: "Sync when plugged in",
                          detail: "Every time the cable connects.",
                          isOn: $kb.autoSync)
                ToggleRow(number: 2, title: "Sync after the Mac wakes",
                          detail: "Fixes drift after sleep, if the cable is connected.",
                          isOn: $kb.syncAfterWake)
                ToggleRow(number: 3, title: "Sync every hour",
                          detail: "While the app is open and the cable is connected.",
                          isOn: $kb.hourlySync)
            }
        }
    }

    private var lastSyncText: String {
        guard let d = kb.lastSync else { return "Not synced yet" }
        return "Last synced " + d.formatted(date: .omitted, time: .shortened)
    }
}

// MARK: Lighting

struct LightingSection: View {
    @EnvironmentObject var kb: Keyboard
    private let grid = [GridItem(.adaptive(minimum: 112), spacing: 8)]
    private let swatches: [UInt32] = [0xFF0000, 0xFF7A00, 0xFFD400, 0x00D26A, 0x00C8FF, 0x0050FF, 0x8A2BE2, 0xFF2D95, 0xFFFFFF]

    var body: some View {
        Band {
            SectionHeader(title: "Lighting", subtitle: "Effect, colour, brightness and speed. Saved on the keyboard.")
            Card {
                FieldLabel(text: "Effect")
                LazyVGrid(columns: grid, alignment: .leading, spacing: 8) {
                    ForEach(LightMode.allCases) { mode in
                        Chip(title: mode.title, selected: kb.lighting.mode == mode) { kb.lighting.mode = mode }
                    }
                }

                FieldLabel(text: "Colour")
                HStack(spacing: 10) {
                    ForEach(swatches, id: \.self) { hex in
                        Button {
                            kb.lighting.red = Int((hex >> 16) & 0xFF)
                            kb.lighting.green = Int((hex >> 8) & 0xFF)
                            kb.lighting.blue = Int(hex & 0xFF)
                            kb.lighting.rainbow = false
                        } label: {
                            RoundedRectangle(cornerRadius: Theme.uiRadius, style: .continuous)
                                .fill(Color(hex: hex))
                                .frame(width: 30, height: 30)
                                .overlay(RoundedRectangle(cornerRadius: Theme.uiRadius, style: .continuous)
                                    .strokeBorder(isSelected(hex) ? Theme.snow : Theme.snow.opacity(0.1),
                                                  lineWidth: isSelected(hex) ? 2 : 1))
                        }
                        .buttonStyle(.plain)
                    }
                    ColorPicker("", selection: colorBinding, supportsOpacity: false)
                        .labelsHidden()
                    Spacer(minLength: 16)
                    Toggle("Rainbow", isOn: $kb.lighting.rainbow)
                        .toggleStyle(.switch)
                        .font(.system(size: 14, weight: .medium))
                }

                HStack(alignment: .top, spacing: 32) {
                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel(text: "Brightness  \(kb.lighting.brightness)")
                        Slider(value: intBinding(\.brightness), in: 0...5, step: 1).tint(Theme.snow)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel(text: "Speed  \(kb.lighting.speed)")
                        Slider(value: intBinding(\.speed), in: 0...5, step: 1).tint(Theme.snow)
                    }
                }

                FieldLabel(text: "Direction")
                HStack(spacing: 8) {
                    ForEach(LightDirection.allCases) { d in
                        Chip(title: d.title, selected: kb.lighting.direction == d) { kb.lighting.direction = d }
                            .frame(width: 96)
                    }
                }

                Button("Apply lighting") { kb.applyLighting() }
                    .buttonStyle(PillButtonStyle())
                    .disabled(kb.link != .wired || kb.busy)
                    .padding(.top, 4)
            }
        }
    }

    private func isSelected(_ hex: UInt32) -> Bool {
        !kb.lighting.rainbow
            && kb.lighting.red == Int((hex >> 16) & 0xFF)
            && kb.lighting.green == Int((hex >> 8) & 0xFF)
            && kb.lighting.blue == Int(hex & 0xFF)
    }

    private var colorBinding: Binding<Color> {
        Binding(
            get: {
                Color(.sRGB, red: Double(kb.lighting.red) / 255, green: Double(kb.lighting.green) / 255,
                      blue: Double(kb.lighting.blue) / 255, opacity: 1)
            },
            set: { color in
                guard let c = NSColor(color).usingColorSpace(.sRGB) else { return }
                kb.lighting.red = Int((c.redComponent * 255).rounded())
                kb.lighting.green = Int((c.greenComponent * 255).rounded())
                kb.lighting.blue = Int((c.blueComponent * 255).rounded())
                kb.lighting.rainbow = false
            }
        )
    }

    private func intBinding(_ key: WritableKeyPath<LightingSettings, Int>) -> Binding<Double> {
        Binding(
            get: { Double(kb.lighting[keyPath: key]) },
            set: { kb.lighting[keyPath: key] = Int($0.rounded()) }
        )
    }
}

// MARK: Live (music, Caps indicator)

struct LiveSection: View {
    @EnvironmentObject var kb: Keyboard

    var body: some View {
        Band {
            SectionHeader(title: "Live",
                          subtitle: "Per-key colours streamed to the keyboard's memory only, so nothing is saved and nothing wears out.",
                          badge: "New")
            Card {
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Music mode").font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.bone)
                        Text("Equaliser bars from what your Mac is playing. macOS asks once for Screen Recording permission, which is how apps capture system audio.")
                            .font(.system(size: 13)).foregroundStyle(Theme.ash)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 16)
                    Button { kb.toggleMusic() } label: {
                        Label(kb.musicOn ? "Stop" : "Start", systemImage: kb.musicOn ? "stop.fill" : "waveform")
                    }
                    .buttonStyle(PillButtonStyle())
                    .disabled(kb.link != .wired && !kb.musicOn)
                }
                HStack(spacing: 8) {
                    ForEach(MusicStyle.allCases) { style in
                        Chip(title: style.title, selected: kb.musicStyle == style) { kb.musicStyle = style }
                            .frame(width: 120)
                    }
                }
                MeterView(levels: kb.musicLevels)
                    .frame(height: 56)

                Rectangle().fill(Theme.violetWash).frame(height: 1)

                ToggleRow(number: 1, title: "Caps Lock indicator",
                          detail: "Caps Lock key turns white while Caps Lock is on. The rest of the keyboard shows your colour as a solid light while this is enabled.",
                          isOn: $kb.capsIndicator)
                if kb.capsIndicator {
                    StatusIndicator(label: "Caps Lock", inUse: kb.capsOn)
                        .padding(.leading, 40)
                }

                Rectangle().fill(Theme.violetWash).frame(height: 1)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Test the live channel").font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.bone)
                        Text("Lights each row in a different colour for 3 seconds: red, orange, yellow, green, blue, purple from top to bottom.")
                            .font(.system(size: 13)).foregroundStyle(Theme.ash)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 16)
                    Button("Run test") { kb.testLiveChannel() }
                        .buttonStyle(PillButtonStyle(kind: .ghost))
                        .disabled(kb.link != .wired || kb.musicOn)
                }
            }
        }
    }
}

struct MeterView: View {
    let levels: [Float]

    var body: some View {
        GeometryReader { geo in
            let count = max(levels.count, LiveFrames.bandCount)
            let gap: CGFloat = 4
            let width = (geo.size.width - gap * CGFloat(count - 1)) / CGFloat(count)
            HStack(alignment: .bottom, spacing: gap) {
                ForEach(0..<count, id: \.self) { i in
                    let v = i < levels.count ? CGFloat(levels[i]) : 0
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(Theme.snow.opacity(0.15 + 0.85 * Double(v)))
                        .frame(width: max(2, width), height: max(3, geo.size.height * v))
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

// MARK: Screen

struct ScreenSection: View {
    @EnvironmentObject var kb: Keyboard
    @State private var targeted = false

    var body: some View {
        Band {
            SectionHeader(title: "Screen",
                          subtitle: "Drop an image or GIF. " + ScreenImage.requirements + " Files outside these limits are rejected.",
                          badge: nil)
            HStack(spacing: 8) {
                Chip(title: "Screen GIF", selected: kb.screenMode == .image) { kb.setScreenMode(.image) }
                    .frame(width: 150)
                Chip(title: "Info screen", selected: kb.screenMode == .info) { kb.setScreenMode(.info) }
                    .frame(width: 150)
                Spacer()
                Text(kb.screenMode == .image ? "The keyboard shows your image or GIF." : "The keyboard shows the info card below.")
                    .font(.system(size: 13)).foregroundStyle(Theme.slate)
            }
            if kb.screenMode == .image {
                Card {
                    HStack(alignment: .center, spacing: 28) {
                        ZStack {
                            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                                .fill(targeted ? Theme.snow.opacity(0.12) : Theme.void)
                            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                                .strokeBorder(Theme.snow.opacity(targeted ? 0.5 : 0.15),
                                              style: StrokeStyle(lineWidth: 1, dash: kb.screen == nil ? [4, 4] : []))
                            if let image = kb.screen {
                                AnimatedPreview(image: image)
                                    .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                            } else {
                                VStack(spacing: 6) {
                                    Image(systemName: "photo").font(.system(size: 20)).foregroundStyle(Theme.slate)
                                    Text("Drop here").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.slate)
                                }
                            }
                        }
                        .frame(width: 192, height: 192)

                        VStack(alignment: .leading, spacing: 12) {
                            if let s = kb.screen {
                                Text(kb.screenName).font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.bone)
                                Text(s.frameCount > 1
                                     ? "\(s.frameCount) frames, \(String(format: "%.1f", Double(s.totalDurationMS) / 1000)) s loop. Click the preview to pause."
                                     : "Still image")
                                    .font(.system(size: 14)).foregroundStyle(Theme.ash)
                                Text("\(s.chunks) blocks of 4 KB to send")
                                    .font(.system(size: 13)).foregroundStyle(Theme.slate)
                            } else {
                                Text("No image selected").font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.bone)
                            }
                            HStack(spacing: 10) {
                                Button("Choose image") { kb.chooseScreenImage() }
                                    .buttonStyle(PillButtonStyle(kind: .ghost))
                                Button("Upload to keyboard") { kb.uploadScreen() }
                                    .buttonStyle(PillButtonStyle())
                                    .disabled(kb.screen == nil || kb.link != .wired || kb.busy)
                            }
                            if let p = kb.screenProgress {
                                ProgressView(value: p).tint(Theme.snow).frame(maxWidth: 280)
                            }
                        }
                    }
                }
                .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
                    guard let provider = providers.first else { return false }
                    _ = provider.loadObject(ofClass: URL.self) { url, _ in
                        if let url { Task { @MainActor in kb.loadScreenImage(url) } }
                    }
                    return true
                }
            } else {
                InfoScreenCard()
            }
        }
    }
}

/// Plays the converted frames with the delays the keyboard will use. Click to pause.
struct AnimatedPreview: View {
    let image: ScreenImage
    @State private var start = Date()
    @State private var paused = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.02, paused: paused || image.frameCount < 2)) { context in
            Image(nsImage: frame(at: context.date))
                .resizable()
                .interpolation(.none)
        }
        .onTapGesture { paused.toggle() }
        .overlay(alignment: .bottomTrailing) {
            if paused {
                Image(systemName: "pause.fill")
                    .font(.system(size: 11))
                    .padding(6)
                    .background(Theme.graphite.opacity(0.8), in: Circle())
                    .padding(8)
            }
        }
    }

    private func frame(at date: Date) -> NSImage {
        guard let first = image.frames.first else { return NSImage() }
        let total = image.totalDurationMS
        guard image.frames.count > 1, total > 0 else { return first }
        var t = Int(date.timeIntervalSince(start) * 1000) % total
        for (i, d) in image.delaysMS.enumerated() where i < image.frames.count {
            if t < d { return image.frames[i] }
            t -= d
        }
        return image.frames[image.frames.count - 1]
    }
}

struct InfoScreenCard: View {
    @EnvironmentObject var kb: Keyboard

    var body: some View {
        Card {
            HStack(alignment: .top, spacing: 28) {
                ZStack {
                    RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).fill(Color.black)
                    if let preview = kb.infoPreview {
                        Image(nsImage: preview).resizable().interpolation(.none)
                            .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                    } else {
                        Text("Preview").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.slate)
                    }
                }
                .frame(width: 192, height: 192)

                VStack(alignment: .leading, spacing: 14) {
                    Toggle(isOn: $kb.infoScreenEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Auto refresh").font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.bone)
                            Text("Sends a fresh card at the interval below while the cable is connected.")
                                .font(.system(size: 13)).foregroundStyle(Theme.ash)
                        }
                    }
                    .toggleStyle(.switch)

                    FieldLabel(text: "Show")
                    HStack(spacing: 8) {
                        ForEach(InfoKind.allCases) { k in
                            Chip(title: k.title, selected: kb.infoKind == k) { kb.infoKind = k }.frame(width: 120)
                        }
                    }
                    if kb.infoKind == .weather {
                        TextField("City, e.g. Paris", text: $kb.weatherCity)
                            .textFieldStyle(.plain)
                            .font(.system(size: 14))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Theme.void, in: Capsule())
                            .overlay(Capsule().strokeBorder(Theme.snow.opacity(0.15), lineWidth: 1))
                            .frame(maxWidth: 260)
                    }
                    if kb.infoKind == .dashboard {
                        Text("The time is captured when the card is sent, so it only moves at each refresh. The keyboard's own clock page stays exact.")
                            .font(.system(size: 13)).foregroundStyle(Theme.slate)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if kb.infoKind == .nowPlaying {
                        Text("Reads Music or Spotify. macOS asks once for permission to control them.")
                            .font(.system(size: 13)).foregroundStyle(Theme.slate)
                    }

                    FieldLabel(text: "Refresh every")
                    HStack(spacing: 8) {
                        ForEach([5, 10, 30], id: \.self) { m in
                            Chip(title: "\(m) min", selected: kb.infoInterval == m) { kb.infoInterval = m }.frame(width: 90)
                        }
                    }

                    HStack(spacing: 10) {
                        Button("Preview") { kb.updateInfoScreen(send: false) }
                            .buttonStyle(PillButtonStyle(kind: .ghost))
                        Button("Send now") { kb.updateInfoScreen(send: true) }
                            .buttonStyle(PillButtonStyle())
                            .disabled(kb.link != .wired || kb.busy)
                    }
                    Text("Each refresh rewrites the screen. Longer intervals spare the keyboard's memory.")
                        .font(.system(size: 12)).foregroundStyle(Theme.slate)
                }
            }
        }
    }
}

// MARK: Sleep

struct SleepSection: View {
    @EnvironmentObject var kb: Keyboard

    var body: some View {
        Band {
            SectionHeader(title: "Sleep", subtitle: "Turn the lights and screen off after the keyboard is idle.")
            Card {
                HStack(spacing: 8) {
                    ForEach(SleepTimer.allCases) { t in
                        Chip(title: t.title, selected: kb.sleepTimer == t) { kb.sleepTimer = t }
                            .frame(width: 104)
                    }
                    Spacer(minLength: 24)
                    Button("Apply") { kb.applySleep() }
                        .buttonStyle(PillButtonStyle())
                        .disabled(kb.link != .wired || kb.busy)
                }
            }
        }
    }
}

// MARK: Profiles

struct ProfilesSection: View {
    @EnvironmentObject var kb: Keyboard
    @State private var name = ""

    var body: some View {
        Band {
            SectionHeader(title: "Profiles",
                          subtitle: "Save lighting setups, export them to a file anywhere on your Mac, or import files.")
            Card {
                HStack(spacing: 10) {
                    TextField("Profile name", text: $name)
                        .textFieldStyle(.plain)
                        .font(.system(size: 14))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Theme.void, in: Capsule())
                        .overlay(Capsule().strokeBorder(Theme.snow.opacity(0.15), lineWidth: 1))
                        .frame(maxWidth: 260)
                        .onSubmit(save)
                    Button("Save current lighting", action: save)
                        .buttonStyle(PillButtonStyle())
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    Spacer(minLength: 16)
                    Button { kb.importProfiles() } label: {
                        Label("Import", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(PillButtonStyle(kind: .ghost))
                    Button { kb.exportProfiles() } label: {
                        Label("Export all", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(PillButtonStyle(kind: .ghost))
                    .disabled(kb.profiles.isEmpty)
                }

                if kb.profiles.isEmpty {
                    Text("No profiles yet.").font(.system(size: 14)).foregroundStyle(Theme.slate)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(kb.profiles.enumerated()), id: \.element.id) { index, p in
                            ProfileRow(index: index, profile: p)
                        }
                    }
                }
            }
        }
    }

    private func save() {
        kb.saveProfile(named: name)
        name = ""
    }
}

struct ProfileRow: View {
    @EnvironmentObject var kb: Keyboard
    let index: Int
    let profile: Profile

    var body: some View {
        HStack(spacing: 16) {
            Text(String(format: "%02d", index + 1))
                .font(.system(size: 13, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Theme.slate)
                .frame(width: 24, alignment: .leading)
            swatch.frame(width: 14, height: 14)
            VStack(alignment: .leading, spacing: 2) {
                Text(profile.name).font(.system(size: 16, weight: .medium)).foregroundStyle(Theme.bone)
                Text("\(profile.lighting.mode.title), brightness \(profile.lighting.brightness)")
                    .font(.system(size: 13)).foregroundStyle(Theme.ash)
            }
            Spacer()
            Button("Apply") { kb.applyProfile(profile) }
                .buttonStyle(PillButtonStyle(kind: .ghost))
                .disabled(kb.link != .wired || kb.busy)
            Menu {
                Button("Export...") { kb.exportProfiles(profile) }
                Divider()
                Button("Delete", role: .destructive) { kb.deleteProfile(profile) }
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .foregroundStyle(Theme.ash)
        }
        .padding(.vertical, 10)
    }

    @ViewBuilder private var swatch: some View {
        if profile.lighting.rainbow {
            Circle().fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
        } else {
            Circle().fill(Color(.sRGB, red: Double(profile.lighting.red) / 255,
                                green: Double(profile.lighting.green) / 255,
                                blue: Double(profile.lighting.blue) / 255, opacity: 1))
        }
    }
}

// MARK: Automation

struct AutomationSection: View {
    @EnvironmentObject var kb: Keyboard

    var body: some View {
        Band {
            SectionHeader(title: "Automation", subtitle: "Runs while this app is open and the keyboard is on the cable.")
            Card {
                ToggleRow(number: 1, title: "Lights off when the Mac locks",
                          detail: "Restores your lighting when you unlock.",
                          isOn: $kb.lightsOffWhenLocked)
                ToggleRow(number: 2, title: "Lighting per app",
                          detail: "Switches profile when the app in front changes.",
                          isOn: $kb.perAppProfiles)
                ToggleRow(number: 3, title: "Night mode",
                          detail: "Dims or turns off the lighting during the hours you choose.",
                          isOn: $kb.nightMode)
                if kb.nightMode {
                    HStack(spacing: 12) {
                        FieldLabel(text: "From")
                        hourPicker($kb.nightStartHour)
                        FieldLabel(text: "to")
                        hourPicker($kb.nightEndHour)
                        Spacer(minLength: 16)
                        FieldLabel(text: "Brightness")
                        ForEach(0..<5) { b in
                            Chip(title: b == 0 ? "Off" : "\(b)", selected: kb.nightBrightness == b) { kb.nightBrightness = b }
                                .frame(width: 52)
                        }
                    }
                    .padding(.leading, 40)
                }
                ToggleRow(number: 4, title: "Status colours",
                          detail: "Green while the camera or mic is in use, red when neither is.",
                          isOn: $kb.statusColours)
                if kb.statusColours {
                    HStack(spacing: 20) {
                        StatusIndicator(label: "Camera", inUse: kb.cameraInUse)
                        StatusIndicator(label: "Microphone", inUse: kb.micInUse)
                    }
                    .padding(.leading, 40)
                }

                if kb.perAppProfiles {
                    Rectangle().fill(Theme.violetWash).frame(height: 1)
                    if kb.profiles.isEmpty {
                        Text("Save a profile first, then assign it to apps.")
                            .font(.system(size: 14)).foregroundStyle(Theme.slate)
                    } else {
                        ForEach($kb.rules) { $rule in
                            HStack {
                                Text(rule.appName).font(.system(size: 15, weight: .medium))
                                Spacer()
                                Picker("", selection: $rule.profileID) {
                                    ForEach(kb.profiles) { p in Text(p.name).tag(p.id) }
                                }
                                .labelsHidden()
                                .frame(width: 180)
                                Button {
                                    kb.removeRule(rule)
                                } label: {
                                    Image(systemName: "minus.circle").foregroundStyle(Theme.ash)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        Menu("Add app") {
                            ForEach(kb.runningApps, id: \.processIdentifier) { app in
                                Button(app.localizedName ?? app.bundleIdentifier ?? "App") { kb.addRule(for: app) }
                            }
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        .foregroundStyle(Theme.bone)
                    }
                }
            }
        }
    }
}

private func hourPicker(_ binding: Binding<Int>) -> some View {
    Picker("", selection: binding) {
        ForEach(0..<24) { h in Text(String(format: "%02d:00", h)).tag(h) }
    }
    .labelsHidden()
    .frame(width: 90)
}

struct StatusIndicator: View {
    let label: String
    let inUse: Bool

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(inUse ? Color(hex: 0x34C759) : Color(hex: 0xFF3B30))
                .frame(width: 10, height: 10)
            Text("\(label) \(inUse ? "in use" : "not in use")")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.ash)
        }
    }
}

// MARK: General

struct GeneralSection: View {
    @EnvironmentObject var kb: Keyboard

    var body: some View {
        Band {
            SectionHeader(title: "General", subtitle: "App behaviour, alerts, shortcuts and Shortcuts app actions.")
            Card {
                ToggleRow(number: 1, title: "Launch at login",
                          detail: "Starts with your Mac so clock sync and automations keep running.",
                          isOn: $kb.launchAtLogin)
                ToggleRow(number: 2, title: "Low-battery alert",
                          detail: "Notification when the keyboard drops to 20 % (read over Bluetooth).",
                          isOn: $kb.lowBatteryAlert)
                ToggleRow(number: 3, title: "Global hotkeys",
                          detail: "Work in any app.",
                          isOn: $kb.hotkeysEnabled)
                if kb.hotkeysEnabled {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(HotKeys.all, id: \.id) { key in
                            HStack(spacing: 14) {
                                Text(key.label)
                                    .font(.system(size: 13, weight: .medium))
                                    .monospaced()
                                    .foregroundStyle(Theme.bone)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Theme.snow.opacity(0.2), lineWidth: 1))
                                    .frame(width: 70, alignment: .leading)
                                Text(key.action).font(.system(size: 13)).foregroundStyle(Theme.ash)
                            }
                        }
                    }
                    .padding(.leading, 40)
                }
            }
            Card {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Shortcuts app actions").font(.system(size: 18, weight: .medium)).foregroundStyle(Theme.bone)
                    Text("In Shortcuts, add an \u{201C}Open URLs\u{201D} action with one of these links. They also work in Terminal with: open \"ak820://sync\"")
                        .font(.system(size: 13)).foregroundStyle(Theme.ash)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(Keyboard.urlActions, id: \.url) { item in
                    HStack(spacing: 14) {
                        Text(item.url)
                            .font(.system(size: 13))
                            .monospaced()
                            .foregroundStyle(Theme.bone)
                            .frame(width: 230, alignment: .leading)
                        Text(item.action).font(.system(size: 13)).foregroundStyle(Theme.ash)
                        Spacer()
                        Button { kb.copyToPasteboard(item.url) } label: {
                            Image(systemName: "doc.on.doc").foregroundStyle(Theme.ash)
                        }
                        .buttonStyle(.plain)
                        .help("Copy")
                    }
                }
            }
        }
    }
}

// MARK: Activity

struct ActivitySection: View {
    @EnvironmentObject var kb: Keyboard

    var body: some View {
        Band {
            SectionHeader(title: "Activity", subtitle: "Every command sent to the keyboard, with errors. Export it when reporting a problem.")
            Card {
                HStack(spacing: 10) {
                    Text("\(kb.log.count) entries").font(.system(size: 13)).foregroundStyle(Theme.slate)
                    Spacer()
                    Button("Clear") { kb.clearLog() }
                        .buttonStyle(PillButtonStyle(kind: .ghost))
                        .disabled(kb.log.isEmpty)
                    Button { kb.exportLog() } label: {
                        Label("Export log", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(PillButtonStyle())
                    .disabled(kb.log.isEmpty)
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(kb.log.suffix(300).reversed())) { entry in
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Text(entry.date, format: .dateTime.hour().minute().second())
                                    .foregroundStyle(Theme.slate)
                                Text(entry.text)
                                    .foregroundStyle(entry.isError ? Theme.amber : Theme.ash)
                                    .textSelection(.enabled)
                            }
                            .font(.system(size: 12))
                            .monospaced()
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 240)
            }
        }
    }
}

struct ToggleRow: View {
    let number: Int
    let title: String
    let detail: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Text(String(format: "%02d", number))
                    .font(.system(size: 13, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.slate)
                    .frame(width: 24, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 16, weight: .medium)).foregroundStyle(Theme.bone)
                    Text(detail).font(.system(size: 13)).foregroundStyle(Theme.ash)
                }
            }
        }
        .toggleStyle(.switch)
    }
}

// MARK: Footer

struct Footer: View {
    var body: some View {
        Band {
            Text("Settings can only be changed over the USB cable with the switch set to wired. Over Bluetooth the keyboard exposes no configuration channel; this app only reads the battery level there. Protocol recovered from the AJAZZ driver v1.0.0.5 and TFTTimeSync, cross-checked with gusleig/ajazz-ak820-pro-mac (MIT).")
                .font(.system(size: 12))
                .foregroundStyle(Theme.slate)
                .lineSpacing(3)
                .padding(.bottom, 60)
        }
    }
}
