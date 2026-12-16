import Foundation

/// One physical key, from the AJAZZ driver's layouts/rgb-keyboard.xml (AK820 Pro, 81 keys).
/// `index` is both key_index and light_index; it addresses the key in remap and per-key colour tables.
/// x/y/w/h are the key's rectangle on the driver's 800x300 keyboard picture.
struct KeyInfo: Identifiable, Hashable {
    let name: String
    let code: Int       // default HID usage
    let index: Int
    let row: Int
    let col: Int
    let x: Int, y: Int, w: Int, h: Int
    let fnLocked: Bool  // fnlayer_disable: cannot be reassigned on the Fn layer
    var id: Int { index }
}

enum KeyLayout {
    static let width = 800
    static let height = 300
    static let keys: [KeyInfo] = [
        KeyInfo(name: "Esc", code: 0x29, index: 1, row: 0, col: 0, x: 95, y: 22, w: 28, h: 28, fnLocked: true),
        KeyInfo(name: "F1", code: 0x3a, index: 2, row: 0, col: 1, x: 141, y: 22, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "F2", code: 0x3b, index: 3, row: 0, col: 2, x: 179, y: 22, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "F3", code: 0x3c, index: 4, row: 0, col: 3, x: 217, y: 22, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "F4", code: 0x3d, index: 5, row: 0, col: 5, x: 255, y: 22, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "F5", code: 0x3e, index: 6, row: 0, col: 6, x: 302, y: 22, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "F6", code: 0x3f, index: 7, row: 0, col: 7, x: 339, y: 22, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "F7", code: 0x40, index: 8, row: 0, col: 8, x: 377, y: 22, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "F8", code: 0x41, index: 9, row: 0, col: 9, x: 415, y: 22, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "F9", code: 0x42, index: 10, row: 0, col: 10, x: 462, y: 22, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "F10", code: 0x43, index: 11, row: 0, col: 11, x: 500, y: 22, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "F11", code: 0x44, index: 12, row: 0, col: 12, x: 538, y: 22, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "F12", code: 0x45, index: 13, row: 0, col: 13, x: 576, y: 22, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "Delete", code: 0x4c, index: 119, row: 0, col: 14, x: 623, y: 22, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "~`", code: 0x35, index: 19, row: 1, col: 0, x: 95, y: 69, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "!1", code: 0x1e, index: 20, row: 1, col: 1, x: 132, y: 69, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "@2", code: 0x1f, index: 21, row: 1, col: 2, x: 170, y: 69, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "#3", code: 0x20, index: 22, row: 1, col: 3, x: 208, y: 69, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "$4", code: 0x21, index: 23, row: 1, col: 4, x: 246, y: 69, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "%5", code: 0x22, index: 24, row: 1, col: 5, x: 283, y: 69, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "^6", code: 0x23, index: 25, row: 1, col: 6, x: 321, y: 69, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "&7", code: 0x24, index: 26, row: 1, col: 7, x: 359, y: 69, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "*8", code: 0x25, index: 27, row: 1, col: 8, x: 397, y: 69, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "(9", code: 0x26, index: 28, row: 1, col: 9, x: 434, y: 69, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: ")0", code: 0x27, index: 29, row: 1, col: 10, x: 472, y: 69, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "_-", code: 0x2d, index: 30, row: 1, col: 11, x: 510, y: 69, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "+=", code: 0x2e, index: 31, row: 1, col: 12, x: 547, y: 69, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "Backspace", code: 0x2a, index: 103, row: 1, col: 14, x: 585, y: 69, w: 66, h: 28, fnLocked: true),
        KeyInfo(name: "home", code: 0x4a, index: 117, row: 1, col: 15, x: 677, y: 69, w: 28, h: 28, fnLocked: true),
        KeyInfo(name: "Tab", code: 0x2b, index: 37, row: 2, col: 0, x: 95, y: 108, w: 46, h: 28, fnLocked: false),
        KeyInfo(name: "Q", code: 0x14, index: 38, row: 2, col: 1, x: 151, y: 108, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "W", code: 0x1a, index: 39, row: 2, col: 2, x: 189, y: 108, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "E", code: 0x8, index: 40, row: 2, col: 3, x: 227, y: 108, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "R", code: 0x15, index: 41, row: 2, col: 4, x: 265, y: 108, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "T", code: 0x17, index: 42, row: 2, col: 5, x: 302, y: 108, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "Y", code: 0x1c, index: 43, row: 2, col: 6, x: 340, y: 108, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "U", code: 0x18, index: 44, row: 2, col: 7, x: 378, y: 108, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "I", code: 0xc, index: 45, row: 2, col: 8, x: 416, y: 108, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "O", code: 0x12, index: 46, row: 2, col: 9, x: 453, y: 108, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "P", code: 0x13, index: 47, row: 2, col: 10, x: 491, y: 108, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "{[", code: 0x2f, index: 48, row: 2, col: 11, x: 529, y: 108, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "}}", code: 0x30, index: 49, row: 2, col: 12, x: 566, y: 108, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "|\\", code: 0x31, index: 67, row: 2, col: 14, x: 604, y: 108, w: 47, h: 28, fnLocked: true),
        KeyInfo(name: "PgUp", code: 0x4b, index: 118, row: 2, col: 15, x: 677, y: 108, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "CapsLock", code: 0x39, index: 55, row: 3, col: 0, x: 95, y: 145, w: 55, h: 28, fnLocked: false),
        KeyInfo(name: "A", code: 0x4, index: 56, row: 3, col: 2, x: 160, y: 145, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "S", code: 0x16, index: 57, row: 3, col: 3, x: 198, y: 145, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "D", code: 0x7, index: 58, row: 3, col: 4, x: 236, y: 145, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "F", code: 0x9, index: 59, row: 3, col: 5, x: 274, y: 145, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "G", code: 0xa, index: 60, row: 3, col: 6, x: 312, y: 145, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "H", code: 0xb, index: 61, row: 3, col: 7, x: 350, y: 145, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "J", code: 0xd, index: 62, row: 3, col: 8, x: 387, y: 145, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "K", code: 0xe, index: 63, row: 3, col: 9, x: 425, y: 145, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "L", code: 0xf, index: 64, row: 3, col: 10, x: 462, y: 145, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: ":;", code: 0x33, index: 65, row: 3, col: 11, x: 500, y: 145, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "\"'", code: 0x34, index: 66, row: 3, col: 12, x: 538, y: 145, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "Enter", code: 0x28, index: 85, row: 3, col: 14, x: 576, y: 145, w: 75, h: 28, fnLocked: false),
        KeyInfo(name: "PgDn", code: 0x4e, index: 121, row: 3, col: 15, x: 677, y: 145, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "Shift_L", code: 0xe1, index: 73, row: 4, col: 0, x: 95, y: 183, w: 75, h: 28, fnLocked: false),
        KeyInfo(name: "Z", code: 0x1d, index: 74, row: 4, col: 2, x: 179, y: 183, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "X", code: 0x1b, index: 75, row: 4, col: 3, x: 217, y: 183, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "C", code: 0x6, index: 76, row: 4, col: 4, x: 255, y: 183, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "V", code: 0x19, index: 77, row: 4, col: 5, x: 292, y: 183, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "B", code: 0x5, index: 78, row: 4, col: 6, x: 330, y: 183, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "N", code: 0x11, index: 79, row: 4, col: 7, x: 368, y: 183, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "M", code: 0x10, index: 80, row: 4, col: 8, x: 406, y: 183, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: ",<", code: 0x36, index: 81, row: 4, col: 9, x: 443, y: 183, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: ".>", code: 0x37, index: 82, row: 4, col: 10, x: 481, y: 183, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "/?", code: 0x38, index: 83, row: 4, col: 11, x: 519, y: 183, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "Shift_R", code: 0xe5, index: 84, row: 4, col: 14, x: 557, y: 183, w: 55, h: 28, fnLocked: false),
        KeyInfo(name: "↑", code: 0x52, index: 101, row: 4, col: 16, x: 631, y: 192, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "Ctrl_L", code: 0xe0, index: 91, row: 5, col: 0, x: 95, y: 221, w: 37, h: 28, fnLocked: false),
        KeyInfo(name: "Win_L", code: 0xe3, index: 92, row: 5, col: 1, x: 142, y: 221, w: 37, h: 28, fnLocked: true),
        KeyInfo(name: "Alt_L", code: 0xe2, index: 93, row: 5, col: 3, x: 189, y: 221, w: 37, h: 28, fnLocked: false),
        KeyInfo(name: "Space", code: 0x2c, index: 94, row: 5, col: 6, x: 236, y: 221, w: 225, h: 28, fnLocked: false),
        KeyInfo(name: "Alt_R", code: 0xe6, index: 95, row: 5, col: 10, x: 472, y: 221, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "Fn", code: 0xAF, index: 96, row: 5, col: 12, x: 510, y: 221, w: 28, h: 28, fnLocked: true),
        KeyInfo(name: "Ctrl_R", code: 0xE4, index: 98, row: 5, col: 14, x: 548, y: 221, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "←", code: 0x50, index: 99, row: 5, col: 15, x: 594, y: 230, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "↓", code: 0x51, index: 100, row: 5, col: 16, x: 631, y: 230, w: 28, h: 28, fnLocked: false),
        KeyInfo(name: "→", code: 0x4f, index: 102, row: 5, col: 17, x: 669, y: 230, w: 28, h: 28, fnLocked: false),
    ]
    static let capsLock = keys.first { $0.code == 0x39 }
    static let minX = keys.map(\.x).min() ?? 0
    static let maxX = keys.map { $0.x + $0.w }.max() ?? width
}
