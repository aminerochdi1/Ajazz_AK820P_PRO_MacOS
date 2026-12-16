import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}

/// Tokens from the "Dimension" style reference: matte-black canvas, frosted-glass panels,
/// white pill CTA, hairline borders, weight-500 headlines, one amber-to-cobalt hero gradient.
enum Theme {
    static let void = Color(hex: 0x0A0A0A)        // page background
    static let graphite = Color(hex: 0x161616)    // elevated panels, text on white
    static let glass = Color(hex: 0xD4D4D4).opacity(0.10)
    static let snow = Color.white
    static let bone = Color(hex: 0xEDEDED)        // primary text
    static let ash = Color(hex: 0xC2C2C2)         // secondary text
    static let slate = Color(hex: 0x686868)       // muted text
    static let smoke = Color(hex: 0xB2B2B2)       // idle / disabled text
    static let hairline = Color(hex: 0xE5E5E5)
    static let violet = Color(hex: 0x6B62F2)      // gradient washes only
    static let amber = Color(hex: 0xF2A65A)       // error text (taken from the hero gradient)

    static let uiRadius: CGFloat = 10
    static let cardRadius: CGFloat = 24
    static let navRadius: CGFloat = 19
    static let pageWidth: CGFloat = 920

    static let heroGradient = LinearGradient(
        colors: [Color(hex: 0xF6B26B), Color(hex: 0xE9785A), Color(hex: 0x8B5FD6), Color(hex: 0x2F55E0)],
        startPoint: .leading, endPoint: .trailing)

    static let violetWash = LinearGradient(
        stops: [.init(color: .clear, location: 0), .init(color: .clear, location: 0.4),
                .init(color: Color(hex: 0x6B62F2).opacity(0.565), location: 0.5),
                .init(color: .clear, location: 0.6), .init(color: .clear, location: 1)],
        startPoint: .leading, endPoint: .trailing)
}

struct PillButtonStyle: ButtonStyle {
    enum Kind { case primary, ghost }
    var kind: Kind
    @Environment(\.isEnabled) private var isEnabled

    init(kind: Kind = .primary) { self.kind = kind }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .medium))
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .foregroundStyle(kind == .primary ? Theme.graphite : Theme.snow.opacity(0.85))
            .background(Capsule().fill(kind == .primary ? Theme.snow : Color.clear))
            .overlay(Capsule().strokeBorder(kind == .ghost ? Theme.hairline.opacity(0.6) : Color.clear, lineWidth: 1))
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.35)
            .contentShape(Capsule())
    }
}

struct LinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(Theme.bone)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct Chip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .tracking(0.33)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity)
                .foregroundStyle(selected ? Theme.graphite : Theme.bone)
                .background(Capsule().fill(selected ? Theme.snow : Theme.glass))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct Band<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 20) { content }
            .frame(maxWidth: Theme.pageWidth, alignment: .leading)
            .padding(.horizontal, 48)
            .padding(.top, 88)   // clears the floating nav bar when a section is scrolled to the top
            .frame(maxWidth: .infinity)
    }
}

/// Frosted glass panel: 10 % #d4d4d4, 24 pt radius, 1 px inset white at 10 %. No shadow.
struct Card<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 18) { content }
            .padding(28)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).fill(Theme.glass))
            .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .strokeBorder(Theme.snow.opacity(0.1), lineWidth: 1))
    }
}

struct SectionHeader: View {
    let title: String
    var subtitle: String?
    var badge: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(title)
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(Theme.bone)
                if let badge {
                    Text(badge)
                        .font(.system(size: 12, weight: .medium))
                        .tracking(0.33)
                        .foregroundStyle(Theme.smoke)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .overlay(Capsule().strokeBorder(Theme.hairline.opacity(0.5), lineWidth: 1))
                }
            }
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 16))
                    .foregroundStyle(Theme.ash)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct FieldLabel: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .medium))
            .tracking(0.33)
            .foregroundStyle(Theme.ash)
    }
}
