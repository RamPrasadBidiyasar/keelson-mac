import AppKit
import CoreText
import SwiftUI

/// Colour maths of the phone app's Shade class: re-tinting a colour to a hue at the same luminance.
enum Shade {
    static func luminance(_ rgb: UInt32) -> Double {
        func linear(_ value: UInt32) -> Double {
            let channel = Double(value) / 255
            return channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear((rgb >> 16) & 0xFF) + 0.7152 * linear((rgb >> 8) & 0xFF) + 0.0722 * linear(rgb & 0xFF)
    }

    private static func toHsl(_ rgb: UInt32) -> (Double, Double, Double) {
        let r = Double((rgb >> 16) & 0xFF) / 255, g = Double((rgb >> 8) & 0xFF) / 255, b = Double(rgb & 0xFF) / 255
        let high = max(r, g, b), low = min(r, g, b)
        let l = (high + low) / 2
        var h = 0.0, s = 0.0
        if high != low {
            let d = high - low
            s = l > 0.5 ? d / (2 - high - low) : d / (high + low)
            if high == r {
                h = (g - b) / d + (g < b ? 6 : 0)
            } else if high == g {
                h = (b - r) / d + 2
            } else {
                h = (r - g) / d + 4
            }
            h /= 6
        }
        return (h, s, l)
    }

    private static func hsl(_ h: Double, _ s: Double, _ l: Double) -> UInt32 {
        if s == 0 {
            let v = UInt32((l * 255).rounded())
            return v << 16 | v << 8 | v
        }
        func part(_ p: Double, _ q: Double, _ t0: Double) -> Double {
            var t = t0
            if t < 0 { t += 1 }
            if t > 1 { t -= 1 }
            if t < 1.0 / 6 { return p + (q - p) * 6 * t }
            if t < 0.5 { return q }
            if t < 2.0 / 3 { return p + (q - p) * (2.0 / 3 - t) * 6 }
            return p
        }
        let q = l < 0.5 ? l * (1 + s) : l + s - l * s, p = 2 * l - q
        let r = UInt32((part(p, q, h + 1.0 / 3) * 255).rounded())
        let g = UInt32((part(p, q, h) * 255).rounded())
        let b = UInt32((part(p, q, h - 1.0 / 3) * 255).rounded())
        return r << 16 | g << 8 | b
    }

    static func rehue(_ rgb: UInt32, _ hueDegrees: Double, _ satScale: Double) -> UInt32 {
        let (_, s0, _) = toHsl(rgb)
        let h = (hueDegrees.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) / 360
        let s = min(1, s0 * satScale)
        let target = luminance(rgb)
        var low = 0.0, high = 1.0
        for _ in 0..<24 {
            let mid = (low + high) / 2
            if luminance(hsl(h, s, mid)) < target { low = mid } else { high = mid }
        }
        let a = hsl(h, s, low), b = hsl(h, s, high)
        return abs(luminance(a) - target) <= abs(luminance(b) - target) ? a : b
    }

    static func flip(_ rgb: UInt32) -> UInt32 {
        let (h, s, l) = toHsl(rgb)
        return hsl(h, s * 0.85, 0.10 + 0.80 * (1 - l))
    }
}

/// The colour themes of the phone app. The first is the original indigo; a new learner starts with "teal" (Sea).
struct ColourTheme: Identifiable {
    let id, name: String
    let neutralHue, neutralSat, brandHue, brandSat, brandSatDark: Double

    static let all = [
        ColourTheme(id: "indigo", name: "Indigo", neutralHue: 0, neutralSat: 1, brandHue: 0, brandSat: 1, brandSatDark: 1),
        ColourTheme(id: "teal", name: "Sea", neutralHue: 175, neutralSat: 0.55, brandHue: 187, brandSat: 1.5, brandSatDark: 0.45),
        ColourTheme(id: "plum", name: "Plum", neutralHue: 325, neutralSat: 0.45, brandHue: 312, brandSat: 0.95, brandSatDark: 0.62),
        ColourTheme(id: "slate", name: "Slate", neutralHue: 215, neutralSat: 0.45, brandHue: 213, brandSat: 1, brandSatDark: 0.55),
        ColourTheme(id: "clay", name: "Clay", neutralHue: 28, neutralSat: 1.15, brandHue: 22, brandSat: 1.15, brandSatDark: 0.55),
        // The Mac's one look: near-neutral greys like macOS itself, with the calm sea-blue accent.
        ColourTheme(id: "mac", name: "Mac", neutralHue: 215, neutralSat: 0.18, brandHue: 192, brandSat: 1.3, brandSatDark: 0.5),
    ]

    static func of(_ id: String) -> ColourTheme { all.first { $0.id == id } ?? all[0] }

    func neutral(_ rgb: UInt32) -> UInt32 {
        return id == "indigo" ? rgb : Shade.rehue(rgb, neutralHue, neutralSat)
    }

    func brand(_ rgb: UInt32, dark: Bool) -> UInt32 {
        guard id != "indigo" else { return rgb }
        var saturation = dark ? brandSatDark : brandSat
        if Shade.luminance(rgb) > 0.35 {
            saturation = min(saturation, 0.6)
        }
        return Shade.rehue(rgb, brandHue, saturation)
    }
}

/// The app's colours for one look (light or dark) and colour theme, named as in the phone app.
struct Palette {
    let dark: Bool
    let paper, card, line, lineOpt, lineSoft, divider, buttonLine, hover, chip: Color
    let ink, ink2, muted, body, disabledBg, disabledInk: Color
    let brand, brandDark, brandSoft, brandBg, brandOn, navy, navyTrack, navySoft, onNavy: Color
    let correct, correctBg, correctInk, wrong, wrongBg, wrongInk, wrongSeg: Color
    let saffron, saffronBg, saffronInk, saffronIcon, weak, skipped: Color
    let softBar, calendarEmpty, markBg, mark: Color

    static func color(_ rgb: UInt32) -> Color {
        return Color(.sRGB, red: Double((rgb >> 16) & 0xFF) / 255, green: Double((rgb >> 8) & 0xFF) / 255,
                     blue: Double(rgb & 0xFF) / 255, opacity: 1)
    }

    // swiftlint:disable:next function_body_length
    /// The Mac app has one colour look in light and dark; the phone's colour choice in the shared file is kept but not used.
    init(dark: Bool) {
        let theme = ColourTheme.of("mac")
        let n: (UInt32) -> Color = { Palette.color(theme.neutral($0)) }
        let b: (UInt32) -> Color = { Palette.color(theme.brand($0, dark: dark)) }
        let c: (UInt32) -> Color = { Palette.color($0) }
        let flipLight: (UInt32) -> UInt32 = { dark ? Shade.flip($0) : $0 }
        self.dark = dark
        if !dark {
            paper = n(0xF7F4EE); card = n(0xFFFFFF); line = n(0xE7E1D6); lineOpt = n(0xE2DBCE); lineSoft = n(0xEFEAE1)
            divider = n(0xECE6DA); buttonLine = n(0xD9D2C4); hover = n(0xF4F0E8); chip = n(0xEFEAE1)
            ink = n(0x1C1B19); ink2 = n(0x5C574F); muted = n(0x6B655C); body = n(0x2E2B27); disabledBg = n(0xE4DFD4)
            disabledInk = n(0x8A8478)
            brand = b(0x3B3FB6); brandDark = b(0x2A2E8F); brandSoft = b(0xECE8F9); brandBg = b(0xF3F2FD); brandOn = b(0xD6D8FA)
            navy = b(0x1F2156); navyTrack = b(0x34377A); navySoft = b(0xC9CBF2)
            correct = c(0x1F7A4D); correctBg = c(0xE3F3EA); correctInk = c(0x17603C)
            wrong = c(0xB83A1E); wrongBg = c(0xFBE8E2); wrongInk = c(0x9A2F17); wrongSeg = c(0xC2502C)
            saffron = c(0xE8860C); saffronBg = c(0xFFF4E5); saffronInk = c(0x9A4A06); saffronIcon = c(0xB45309)
            weak = c(0xD0612F); skipped = n(0xB8B0A2)
            softBar = b(0xB9BBEA)
        } else {
            paper = n(0x141311); card = n(0x1F1D1A); line = n(0x34302B); lineOpt = n(0x3B3731); lineSoft = n(0x2B2824)
            divider = n(0x2D2A26); buttonLine = n(0x48433C); hover = n(0x292622); chip = n(0x2B2824)
            ink = n(0xEEEAE3); ink2 = n(0xBDB6AA); muted = n(0xA39C90); body = n(0xDDD8CF); disabledBg = n(0x2F2C28)
            disabledInk = n(0x7D776D)
            brand = b(0xA4A7F6); brandDark = b(0xBDC0F9); brandSoft = b(0x2C2B54); brandBg = b(0x23223F); brandOn = b(0x2E3178)
            navy = b(0x252860); navyTrack = b(0x3B3F88); navySoft = b(0xC9CBF2)
            correct = c(0x74CF9F); correctBg = c(0x17301F); correctInk = c(0x95DCB4)
            wrong = c(0xF28E72); wrongBg = c(0x3B1E16); wrongInk = c(0xF6A991); wrongSeg = c(0xE2764F)
            saffron = c(0xF5A63F); saffronBg = c(0x3A2A12); saffronInk = c(0xF6BD6E); saffronIcon = c(0xF2A447)
            weak = c(0xE88A5C); skipped = n(0x6F695F)
            softBar = b(0x3B3F88)
        }
        onNavy = c(0xFFFFFF)
        calendarEmpty = n(flipLight(0xF1ECE3))
        markBg = c(flipLight(0xFFF4E5))
        mark = c(flipLight(0xD97706))
    }
}

private struct PaletteKey: EnvironmentKey {
    static let defaultValue = Palette(dark: false)
}

extension EnvironmentValues {
    var palette: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}

/// The Mukta font of the phone app, registered from the app's resources; the system font when it is missing.
enum Typeface {
    private static var registered = false

    static func register(_ folder: URL) {
        guard !registered else { return }
        registered = true
        for name in ["mukta_regular", "mukta_semibold", "mukta_bold"] {
            let url = folder.appendingPathComponent(name + ".ttf")
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    /// The pages were first drawn at the phone's sizes; this maps them onto the Mac's scale, where body text is 13 pt,
    /// headlines 13 pt semibold and page numbers at most 22 pt. The system font (SF, with the system's Devanagari for
    /// Hindi) is used, as in Apple's own apps.
    static func mac(_ size: CGFloat) -> CGFloat {
        switch size {
        case ..<13: return 11
        case ..<15: return 12
        case ..<17: return 13
        case ..<18: return 14
        case ..<20: return 15
        case ..<22: return 17
        case ..<26: return 20
        case ..<34: return 22
        default: return 28
        }
    }

    static func regular(_ size: CGFloat) -> Font { .system(size: mac(size)) }
    static func semi(_ size: CGFloat) -> Font { .system(size: mac(size), weight: .medium) }
    static func bold(_ size: CGFloat) -> Font { .system(size: mac(size), weight: .semibold) }
}
