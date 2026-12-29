import SwiftUI

/// Each subject's own colour and symbol, used on every page so a subject is known at a glance.
struct SubjectLook {
    let symbol: String
    let light: UInt32
    let dark: UInt32

    static func of(_ code: String) -> SubjectLook {
        switch code {
        case "sad": return SubjectLook(symbol: "gearshape.2", light: 0x2F6FDE, dark: 0x7AA7F5)
        case "prog": return SubjectLook(symbol: "chevron.left.forwardslash.chevron.right", light: 0x7A4BD6, dark: 0xB49BF5)
        case "spm": return SubjectLook(symbol: "calendar.badge.clock", light: 0xC0700A, dark: 0xF2B45A)
        case "dbms": return SubjectLook(symbol: "cylinder.split.1x2", light: 0x0F8A84, dark: 0x5FD0C8)
        case "net": return SubjectLook(symbol: "network", light: 0x1E7FB8, dark: 0x6FC0EE)
        case "gk": return SubjectLook(symbol: "globe.asia.australia", light: 0xC2416B, dark: 0xF08BAA)
        case "reason": return SubjectLook(symbol: "brain.head.profile", light: 0x3D8B2F, dark: 0x8FD27E)
        default: return SubjectLook(symbol: "book", light: 0x5C574F, dark: 0xBDB6AA)
        }
    }

    func color(_ palette: Palette) -> Color { Palette.color(palette.dark ? dark : light) }

    /// A light wash of the subject colour, for tiles and tints.
    func wash(_ palette: Palette) -> Color { color(palette).opacity(palette.dark ? 0.18 : 0.12) }
}

/// The subject's symbol on a rounded square of its colour.
struct SubjectIcon: View {
    @Environment(\.palette) private var palette
    let code: String
    var size: CGFloat = 32
    var filled = false

    var body: some View {
        let look = SubjectLook.of(code)
        Image(systemName: look.symbol)
            .font(.system(size: size * 0.44, weight: .semibold))
            .foregroundColor(filled ? .white : look.color(palette))
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(filled ? look.color(palette) : look.wash(palette)))
    }
}

/// A raised surface: card colour, hairline border and a soft shadow in the light look.
struct Raised: ViewModifier {
    @Environment(\.palette) private var palette
    var radius: CGFloat = 12
    var fill: Color?

    func body(content: Content) -> some View {
        content
            .background(
                // The shadow belongs to the card's shape only, so text inside never gets a halo.
                RoundedRectangle(cornerRadius: radius, style: .continuous).fill(palette.card)
                    .shadow(color: Color.black.opacity(palette.dark ? 0.35 : 0.06), radius: palette.dark ? 6 : 10, x: 0, y: palette.dark ? 2 : 4)
                    .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(fill ?? Color.clear))
            )
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .stroke(palette.dark ? Color.white.opacity(0.07) : Color.black.opacity(0.06), lineWidth: 1))
    }
}

extension View {
    func raised(radius: CGFloat = 12, fill: Color? = nil) -> some View {
        modifier(Raised(radius: radius, fill: fill))
    }
}

/// Large figures in the rounded system font, as in Apple's Fitness and Health.
enum Numeral {
    static func big(_ size: CGFloat) -> Font { .system(size: size, weight: .bold, design: .rounded) }
}

/// A key cap such as "1" or "⏎", for keyboard hints.
struct KeyCap: View {
    @Environment(\.palette) private var palette
    let key: String

    var body: some View {
        Text(key)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundColor(palette.ink2)
            .frame(minWidth: 18, minHeight: 18)
            .padding(.horizontal, 3)
            .background(RoundedRectangle(cornerRadius: 4).fill(palette.hover))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(palette.buttonLine, lineWidth: 0.5))
    }
}
