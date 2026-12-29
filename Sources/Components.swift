import SwiftUI

/// A page body: scrolls and uses the window's width, as Mac apps do. Pages of running text pass a reading width.
struct Page<Content: View>: View {
    @Environment(\.palette) private var palette
    var width: CGFloat = 1600
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                content()
            }
            .frame(maxWidth: width, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background(palette.paper)
    }
}

/// A section heading inside a page, as in Apple's own apps: 13 pt semibold with an optional muted note.
struct SectionHeader: View {
    @Environment(\.palette) private var palette
    let title: String
    var note = ""

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundColor(palette.ink)
            Spacer()
            Text(note).font(.system(size: 11)).foregroundColor(palette.muted)
        }
        .padding(.top, 4)
    }
}

/// The page title with a short line on the right, as on the phone's boards.
struct TitleRow: View {
    @Environment(\.palette) private var palette
    let title: String
    var meta = ""

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(Typeface.bold(28)).foregroundColor(palette.ink)
            Spacer()
            Text(meta).font(Typeface.regular(14)).foregroundColor(palette.muted)
        }
    }
}

/// A white card with a thin border.
struct Card<Content: View>: View {
    @Environment(\.palette) private var palette
    var padding: CGFloat = 16
    var fill: Color?
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .raised(fill: fill)
    }
}

/// A thin progress bar.
struct Bar: View {
    @Environment(\.palette) private var palette
    let fraction: Double
    var color: Color?
    var track: Color?
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(track ?? palette.lineSoft)
                Capsule().fill(color ?? palette.brand)
                    .frame(width: max(0, min(1, fraction)) * geometry.size.width)
            }
        }
        .frame(height: height)
    }
}

/// A ring that fills clockwise from the top.
struct Ring<Content: View>: View {
    let fraction: Double
    let color: Color
    let track: Color
    var lineWidth: CGFloat = 6
    var size: CGFloat = 56
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: lineWidth)
            Circle().trim(from: 0, to: max(0, min(1, fraction)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            content()
        }
        .frame(width: size, height: size)
    }
}

/// A small rounded label.
struct Tag: View {
    let text: String
    let background: Color
    let foreground: Color

    var body: some View {
        Text(text)
            .font(Typeface.semi(12))
            .foregroundColor(foreground)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 5).fill(background))
    }
}

/// A rounded square with a symbol, as the phone's icon tiles.
struct IconTile: View {
    let symbol: String
    let background: Color
    let foreground: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(foreground)
            .frame(width: 26, height: 26)
            .background(RoundedRectangle(cornerRadius: 6).fill(background))
    }
}

/// The main button of a view: the system's prominent push button at its normal Mac size, never stretched across the
/// window. Apple's guidelines ask for one such button per view.
struct FilledButton: PrimitiveButtonStyle {
    @Environment(\.palette) private var palette
    var color: Color?
    var textColor: Color?

    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) {
            configuration.label
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .tint(color ?? palette.brand)
    }
}

/// A second button: the system's bordered push button.
struct OutlineButton: PrimitiveButtonStyle {
    @Environment(\.palette) private var palette
    var color: Color?
    var line: Color?

    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) {
            configuration.label.foregroundColor(color)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
    }
}

/// A row that reacts to the pointer and to clicks, for lists.
struct RowButton: ButtonStyle {
    @Environment(\.palette) private var palette

    func makeBody(configuration: Configuration) -> some View {
        RowBody(configuration: configuration, palette: palette)
    }

    private struct RowBody: View {
        let configuration: Configuration
        let palette: Palette
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .background(RoundedRectangle(cornerRadius: 6).fill(configuration.isPressed || isHovered ? palette.hover : Color.clear))
                .onHover { isHovered = $0 }
        }
    }
}

/// A choice chip.
struct Chip: View {
    @Environment(\.palette) private var palette
    let text: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.system(size: 12, weight: isOn ? .semibold : .regular))
                .foregroundColor(isOn ? palette.brand : palette.ink2)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(RoundedRectangle(cornerRadius: 6).fill(isOn ? palette.brandSoft : Color.clear))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(isOn ? Color.clear : palette.line, lineWidth: 0.5))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A row of an icon tile, a bold title and a muted line, as in Today's plan.
struct TaskRow: View {
    @Environment(\.palette) private var palette
    let symbol: String
    let tileBg: Color
    let tileFg: Color
    let title: String
    let sub: String
    var pill: String?
    var action: (() -> Void)?

    var body: some View {
        let row = HStack(spacing: 12) {
            IconTile(symbol: symbol, background: tileBg, foreground: tileFg)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(Typeface.bold(15)).foregroundColor(palette.ink).lineLimit(2)
                Text(sub).font(Typeface.regular(13)).foregroundColor(palette.muted).lineLimit(2)
            }
            Spacer(minLength: 8)
            if let pill = pill {
                Tag(text: pill, background: palette.saffronBg, foreground: palette.saffronInk)
            }
            if action != nil {
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundColor(palette.muted)
            }
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 6)
        if let action = action {
            Button(action: action) { row }.buttonStyle(RowButton())
        } else {
            row
        }
    }
}

/// A search field in the warm-paper style.
struct SearchField: View {
    @Environment(\.palette) private var palette
    let prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundColor(palette.muted)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(Typeface.regular(15))
                .foregroundColor(palette.ink)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundColor(palette.muted)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
        .background(RoundedRectangle(cornerRadius: 12).fill(palette.card))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.line, lineWidth: 1))
    }
}

/// Question text as the content files write it: `_{x}` is a subscript, and lines between two lines of three backticks
/// are code or a table, kept in a fixed-width font that scrolls sideways.
struct RichText: View {
    @Environment(\.palette) private var palette
    let text: String
    var size: CGFloat = 17
    var bold = true
    var color: Color?

    /// Text with subscripts, for options and explanations.
    static func inline(_ text: String, font: Font, smallFont: Font) -> Text {
        var result = Text("")
        var rest = Substring(text)
        while let open = rest.range(of: "_{"), let close = rest[open.upperBound...].firstIndex(of: "}") {
            result = result + Text(String(rest[..<open.lowerBound])).font(font)
            result = result + Text(String(rest[open.upperBound..<close])).font(smallFont).baselineOffset(-3)
            rest = rest[rest.index(after: close)...]
        }
        return result + Text(String(rest)).font(font)
    }

    var body: some View {
        let isShort = text.count <= 160 && !text.contains("\n")
        let fontSize = isShort ? size : size - 1
        let font: Font = .system(size: fontSize, weight: isShort && bold ? .semibold : bold ? .medium : .regular)
        let parts = text.components(separatedBy: "```")
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(parts.enumerated()), id: \.offset) { index, raw in
                let part = RichText.trim(raw)
                if !part.isEmpty {
                    if index % 2 == 1 {
                        ScrollView(.horizontal) {
                            Text(part)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(palette.ink)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                        }
                        .background(RoundedRectangle(cornerRadius: 6).fill(palette.hover))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(palette.line, lineWidth: 0.5))
                    } else {
                        RichText.inline(part, font: font, smallFont: .system(size: fontSize * 0.7, weight: .medium))
                            .foregroundColor(color ?? palette.ink)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                }
            }
        }
    }

    /// Drops leading line breaks and trailing space, as the phone does.
    static func trim(_ text: String) -> String {
        var part = Substring(text)
        while part.first == "\n" { part = part.dropFirst() }
        while let last = part.last, last.isWhitespace { part = part.dropLast() }
        return String(part)
    }
}

/// An option's text, a question's explanation and its note.
struct OptionText: View {
    @Environment(\.palette) private var palette
    let text: String

    var body: some View {
        RichText.inline(text, font: .system(size: 14), smallFont: .system(size: 10))
            .foregroundColor(palette.ink)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct Explanation: View {
    @Environment(\.palette) private var palette
    let question: Question
    var color: Color?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RichText.inline(question.explanation, font: .system(size: 13), smallFont: .system(size: 9))
                .foregroundColor(color ?? palette.body)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            if !question.note.isEmpty {
                Text("Note: " + question.note)
                    .font(Typeface.regular(13))
                    .foregroundColor(palette.saffronInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(palette.saffronBg))
            }
        }
    }
}

/// "1 day", "3 days".
func daysText(_ days: Int) -> String { days == 1 ? "1 day" : "\(days) days" }

/// "11,082".
func grouped(_ number: Int) -> String {
    let formatter = NumberFormatter()
    formatter.numberStyle = .decimal
    formatter.locale = Locale(identifier: "en_US")
    return formatter.string(from: NSNumber(value: number)) ?? String(number)
}
