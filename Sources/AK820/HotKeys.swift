import Carbon
import Foundation

/// System-wide hotkeys through Carbon's RegisterEventHotKey (no Accessibility permission needed).
final class HotKeys {
    struct Key {
        let id: UInt32
        let keyCode: UInt32
        let label: String
        let action: String
    }

    /// Control + Option + key.
    static let modifiers = UInt32(controlKey | optionKey)
    static let all: [Key] = [
        Key(id: 1, keyCode: UInt32(kVK_ANSI_L), label: "\u{2303}\u{2325}L", action: "Lights on / off"),
        Key(id: 2, keyCode: UInt32(kVK_ANSI_P), label: "\u{2303}\u{2325}P", action: "Next profile"),
        Key(id: 3, keyCode: UInt32(kVK_ANSI_S), label: "\u{2303}\u{2325}S", action: "Sync clock"),
        Key(id: 4, keyCode: UInt32(kVK_ANSI_N), label: "\u{2303}\u{2325}N", action: "Night mode on / off"),
    ]

    var onPress: ((UInt32) -> Void)?
    private var refs: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?

    func enable() {
        disable()
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return noErr }
            var hotKey = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKey)
            Unmanaged<HotKeys>.fromOpaque(context).takeUnretainedValue().onPress?(hotKey.id)
            return noErr
        }, 1, &spec, context, &handler)

        for key in Self.all {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: OSType(0x414B3832), id: key.id)   // 'AK82'
            if RegisterEventHotKey(key.keyCode, Self.modifiers, id, GetApplicationEventTarget(), 0, &ref) == noErr,
               let ref {
                refs.append(ref)
            }
        }
    }

    func disable() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs = []
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }
}
