import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// ak820:// links from Shortcuts, Terminal (`open ak820://sync`) or a browser.
    func application(_ application: NSApplication, open urls: [URL]) {
        Task { @MainActor in urls.forEach { Keyboard.shared.handle(url: $0) } }
    }
}

@main
struct AK820App: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var keyboard = Keyboard.shared

    var body: some Scene {
        Window("AK820 Pro", id: "main") {
            ContentView()
                .environmentObject(keyboard)
                .frame(minWidth: 900, minHeight: 680)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)

        MenuBarExtra {
            MenuContent().environmentObject(keyboard)
        } label: {
            Image(systemName: "keyboard")
        }
    }
}

struct MenuContent: View {
    @EnvironmentObject var kb: Keyboard
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text(kb.headline)
        if let level = kb.battery { Text("Battery \(level)%") }
        Divider()
        Button("Sync clock") { kb.syncClock() }.disabled(kb.link != .wired)
        Button("Apply lighting") { kb.applyLighting() }.disabled(kb.link != .wired)
        Button(kb.lightsAreOff ? "Lights on" : "Lights off") { kb.toggleLights() }.disabled(kb.link != .wired)
        Toggle("Night mode", isOn: $kb.nightMode)
        Button(kb.musicOn ? "Stop music mode" : "Start music mode") { kb.toggleMusic() }
            .disabled(kb.link != .wired && !kb.musicOn)
        if !kb.profiles.isEmpty {
            Menu("Profiles") {
                ForEach(kb.profiles) { p in
                    Button(p.name) { kb.applyProfile(p) }
                }
            }
            .disabled(kb.link != .wired)
        }
        Divider()
        Button("Open AK820 Pro") {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        Button("Quit") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
