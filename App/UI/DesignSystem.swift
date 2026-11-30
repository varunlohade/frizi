import SwiftUI
import UIKit

/// Frizi tokens from design/app/claude/TOKENS.md (v3). Light mode only, as designed.
enum FZ {
    enum C {
        static let cobalt = Color(hex: 0x2B57EE)
        static let cobaltDeep = Color(hex: 0x1C2F9C)
        static let glow = Color(hex: 0x63E1FF)
        static let waveEnd = Color(hex: 0x4EB8FF)
        static let frost = Color(hex: 0xF3F6FC)
        static let ice = Color(hex: 0xE8F0FF)
        static let iceSheet = Color(hex: 0xE6F0FF)
        static let iceLine = Color(hex: 0xC9D9FF)
        static let iceInk = Color(hex: 0x1F45C9)
        static let tangerine = Color(hex: 0xFF6414)
        static let tangerineTint = Color(hex: 0xFFF0E6)
        static let coral = Color(hex: 0xF2455A)
        static let coralTint = Color(hex: 0xFFF1F2)
        static let ink = Color(hex: 0x141218)
        static let ink2 = Color(hex: 0x4B4E5C)
        static let ink3 = Color(hex: 0x8A8E9C)
        static let track = Color(hex: 0xE6EAF3)
        static let waveTrack = Color(hex: 0xE3E8F2)
        static let tray = Color(hex: 0xE7EAF1)
        static let keyShadow = Color(hex: 0xAEB4C2)
        static let keyUsed = Color(hex: 0xD9DDE6)
        static let cloudFill = Color(hex: 0xF0EEFF)
        static let cloudInk = Color(hex: 0x5B4FD9)
        static let groupedPage = Color(hex: 0xF2F4F8)
        static let line = Color(hex: 0xE6E9F1)
        static let lilac = Color(hex: 0xABA4FF)
    }

    /// Five sizes. SF Pro Rounded, scaled with the user's Dynamic Type setting (read at launch).
    enum T {
        static var display: Font { FZ.font(32, .heavy, .largeTitle) }
        static var title: Font { FZ.font(24, .heavy, .title2) }
        static var bodyHeavy: Font { FZ.font(17, .heavy) }
        static var bodyBold: Font { FZ.font(17, .bold) }
        static var bodySemibold: Font { FZ.font(17, .semibold) }
        static var body: Font { FZ.font(17, .medium) }
        static var captionHeavy: Font { FZ.font(14, .heavy, .footnote) }
        static var caption: Font { FZ.font(14, .semibold, .footnote) }
        static var micro: Font { FZ.font(12, .bold, .caption1) }
    }

    /// A size from the design, scaled like the matching text style. Big numerals grow at most 1.4x.
    static func scaled(_ size: CGFloat, _ style: UIFont.TextStyle = .body) -> CGFloat {
        let v = UIFontMetrics(forTextStyle: style).scaledValue(for: size)
        return size >= 40 ? min(v, size * 1.4) : v
    }

    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular, _ style: UIFont.TextStyle = .body) -> Font {
        .system(size: scaled(size, style), weight: weight, design: .rounded)
    }

    /// The plain SF face, for mock iOS chrome (Settings, notifications, Messages).
    static func sfFont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: scaled(size), weight: weight)
    }

    enum Curve {
        static let out = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.3)
        static let move = Animation.timingCurve(0.77, 0, 0.175, 1, duration: 0.56)
        static let sheet = Animation.spring(response: 0.5, dampingFraction: 0.86)
    }

    static let gutter: CGFloat = 20
    /// Space under a bottom button. On phones with a home bar, the button dips into that bar's safe area,
    /// so no tall empty strip shows under it; SE-size phones keep a small gap.
    static let ctaBottom: CGFloat = UIScreen.main.bounds.height < 700 ? 8 : -10
    /// Screen height against the 852 pt design, clamped, for big illustrations only.
    static var heightScale: CGFloat { min(1.1, max(0.72, UIScreen.main.bounds.height / 852)) }
}

/// "1 word", "3 words".
func plural(_ n: Int, _ one: String, _ many: String? = nil) -> String { "\(n) \(n == 1 ? one : (many ?? one + "s"))" }

extension View {
    func fzDisplay() -> some View { font(FZ.T.display).tracking(-0.6).foregroundStyle(FZ.C.ink) }
    func fzTitle() -> some View { font(FZ.T.title).tracking(-0.4).lineSpacing(2).foregroundStyle(FZ.C.ink) }
}

// MARK: - Fur glow

/// Cobalt with a cyan glow at the top, like Frizi's fur.
struct FurFill<S: Shape>: View {
    var shape: S
    var glow: Double = 1
    var body: some View {
        shape.fill(LinearGradient(stops: [.init(color: Color(hex: 0x3563F5), location: 0), .init(color: FZ.C.cobalt, location: 0.6), .init(color: Color(hex: 0x2850E3), location: 1)],
                                  startPoint: .top, endPoint: .bottom))
            .overlay(shape.fill(EllipticalGradient(colors: [FZ.C.glow, FZ.C.glow.opacity(0)], center: UnitPoint(x: 0.5, y: -0.2), startRadiusFraction: 0, endRadiusFraction: 0.62)).opacity(glow))
            .overlay(shape.fill(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.05))))
            .clipShape(shape)
    }
}

/// Inner shade at the bottom edge: `inset 0 -h 0 color`.
struct BottomShade<S: Shape>: View {
    var shape: S
    var color: Color
    var height: CGFloat
    var body: some View {
        shape.fill(color).mask(shape.fill(.black).overlay(shape.fill(.black).offset(y: -height).blendMode(.destinationOut)).compositingGroup())
            .allowsHitTesting(false)
    }
}

// MARK: - 1. Signature button: fur-glow pill, with micro-animation 1 (press)

enum PillKind { case primary, ghost, white, text, off }

struct PillButtonStyle: ButtonStyle {
    var kind: PillKind = .primary
    var height: CGFloat = 56
    func makeBody(configuration: Configuration) -> some View {
        PillBody(label: configuration.label, kind: kind, height: height, pressed: configuration.isPressed)
    }
}

private struct PillBody<L: View>: View {
    let label: L
    let kind: PillKind
    let height: CGFloat
    let pressed: Bool
    @State private var ripple = false
    @State private var overshoot = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = Capsule()
        label
            .font(FZ.font(17, .heavy))
            .foregroundStyle(kind == .primary ? .white : kind == .off ? Color(hex: 0xAEB3C2) : FZ.C.cobalt)
            .multilineTextAlignment(.center)
            .frame(maxWidth: kind == .text ? nil : .infinity, minHeight: kind == .text ? 40 : height)
            .padding(.horizontal, kind == .text ? 8 : 22)
            .overlay(alignment: .bottom) {
                if kind == .primary {
                    TildeWave(amplitude: 2, period: 14).stroke(.white.opacity(ripple ? 0 : 0.7), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .frame(width: 60, height: 8)
                        .scaleEffect(x: ripple ? 1 : 0.3)
                        .padding(.bottom, 9)
                        .opacity(pressed || ripple ? 1 : 0)
                }
            }
            .background {
                switch kind {
                case .primary:
                    FurFill(shape: shape, glow: pressed ? 0.1 : 1)
                        .overlay(BottomShade(shape: shape, color: Color(red: 18 / 255, green: 34 / 255, blue: 150 / 255).opacity(0.45), height: 4))
                        .shadow(color: FZ.C.cobalt.opacity(0.4), radius: 6, y: 7)
                case .ghost:
                    shape.fill(.white).overlay(shape.strokeBorder(FZ.C.line, lineWidth: 2)).overlay(BottomShade(shape: shape, color: FZ.C.line, height: 4))
                case .white:
                    shape.fill(.white).overlay(BottomShade(shape: shape, color: FZ.C.cobalt.opacity(0.16), height: 3))
                        .shadow(color: Color(red: 10 / 255, green: 20 / 255, blue: 90 / 255).opacity(0.35), radius: 7, y: 6)
                case .off:
                    shape.fill(FZ.C.track).overlay(BottomShade(shape: shape, color: Color(hex: 0xDADFEA), height: 4))
                case .text:
                    Color.clear
                }
            }
            .contentShape(shape)
            .scaleEffect(x: pressed ? 0.975 : (overshoot ? 1.012 : 1), y: pressed ? 0.94 : (overshoot ? 1.03 : 1))
            .animation(reduceMotion ? .easeInOut(duration: 0.15) : (pressed ? .easeOut(duration: 0.11) : .spring(response: 0.25, dampingFraction: 0.55)), value: pressed)
            .onChange(of: pressed) { _, isDown in
                guard kind != .text, !reduceMotion else { return }
                if isDown {
                    ripple = false
                    withAnimation(.easeOut(duration: 0.44)) { ripple = true }
                } else {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.55)) { overshoot = true }
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7).delay(0.12)) { overshoot = false }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { ripple = false }
                }
            }
    }
}

struct PillButton: View {
    let title: String
    var kind: PillKind = .primary
    var id: String? = nil
    let action: () -> Void
    var body: some View {
        Button(title, action: action).buttonStyle(PillButtonStyle(kind: kind))
            .accessibilityIdentifier(id ?? "btn.\(title)")
    }
}

// MARK: - 2. Frizi wave and the progress bar (micro-animation 4)

/// The ñ-tilde wave: period 20 pt, amplitude 2.8 pt at rest.
struct TildeWave: Shape {
    var amplitude: CGFloat = 2.8
    var period: CGFloat = 20
    var phase: CGFloat = 0
    var inset: CGFloat = 3

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(amplitude, phase) }
        set { amplitude = newValue.first; phase = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let mid = rect.midY
        var x = rect.minX + inset
        let end = rect.maxX - inset
        guard end > x else { return p }
        p.move(to: CGPoint(x: x, y: mid + amplitude * sin((x + phase) / period * 2 * .pi)))
        while x < end {
            x = min(x + 1, end)
            p.addLine(to: CGPoint(x: x, y: mid + amplitude * sin((x + phase) / period * 2 * .pi)))
        }
        return p
    }
}

struct WaveProgressBar: View {
    var progress: Double
    var height: CGFloat = 16
    var lineWidth: CGFloat = 6
    @State private var shown: Double = 0
    @State private var amplitude: CGFloat = 2.8
    @State private var travelling = false
    @State private var travelStart = Date()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let gradient = LinearGradient(colors: [FZ.C.cobalt, FZ.C.waveEnd], startPoint: .leading, endPoint: .trailing)

    var body: some View {
        TimelineView(.animation(paused: !travelling)) { ctx in
            let phase = travelling ? CGFloat(ctx.date.timeIntervalSince(travelStart) / 0.42) * 20 : 0
            GeometryReader { geo in
                let style = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
                ZStack(alignment: .leading) {
                    TildeWave(amplitude: 2.8).stroke(FZ.C.waveTrack, style: style)
                    TildeWave(amplitude: amplitude, phase: -phase).stroke(gradient, style: style)
                        .mask(alignment: .leading) { Rectangle().frame(width: max(0, geo.size.width * shown)) }
                }
            }
        }
        .frame(height: height)
        .onAppear { shown = progress }
        .onChange(of: progress) { _, new in
            if reduceMotion { withAnimation(.easeInOut(duration: 0.15)) { shown = new }; return }
            travelStart = Date(); travelling = true
            amplitude = 5.4
            withAnimation(.linear(duration: 0.6)) { shown = new }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                withAnimation(.easeOut(duration: 0.45)) { amplitude = 2.8 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { travelling = false }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Progress")
        .accessibilityValue("\(Int(progress * 100)) percent")
    }
}

// MARK: - 3. Chat-bubble choice row

struct ChoiceRow<Leading: View, Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    let selected: Bool
    var minHeight: CGFloat = 64
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                leading
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(FZ.T.bodyBold)
                    if let subtitle { Text(subtitle).font(FZ.T.caption).foregroundStyle(selected ? .white.opacity(0.85) : FZ.C.ink3) }
                }
                Spacer(minLength: 0)
                trailing
            }
            .foregroundStyle(selected ? .white : FZ.C.ink)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: minHeight)
            .background { ChoiceBackground(selected: selected) }
            .contentShape(Rectangle())
        }
        .buttonStyle(SquashStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension ChoiceRow where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil, selected: Bool, minHeight: CGFloat = 64, @ViewBuilder leading: () -> Leading, action: @escaping () -> Void) {
        self.init(title: title, subtitle: subtitle, selected: selected, minHeight: minHeight, leading: leading, trailing: { EmptyView() }, action: action)
    }
}

/// Unselected: frost bubble. Selected: your sent message, fur glow with a 6 pt bottom-right corner.
struct ChoiceBackground: View {
    let selected: Bool
    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: 22, bottomTrailingRadius: selected ? 6 : 22, topTrailingRadius: 22, style: .continuous)
        ZStack {
            shape.fill(FZ.C.frost)
            FurFill(shape: shape)
                .overlay(BottomShade(shape: shape, color: Color(red: 18 / 255, green: 34 / 255, blue: 150 / 255).opacity(0.35), height: 3))
                .shadow(color: FZ.C.cobalt.opacity(selected ? 0.45 : 0), radius: 6, y: 6)
                .opacity(selected ? 1 : 0)
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: selected)
    }
}

/// A light press squash for tiles and rows.
struct SquashStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(configuration.isPressed ? .easeOut(duration: 0.11) : .spring(response: 0.25, dampingFraction: 0.55), value: configuration.isPressed)
    }
}

// MARK: - 4. Key tile (word tiles look like keyboard keys)

enum KeyState { case normal, used, on }

struct KeyTile: View {
    let word: String
    var state: KeyState = .normal
    var height: CGFloat = 52
    /// Smaller tiles for a long sentence on a short phone, so the prompt and answer keep room above the tray.
    var compact = false
    /// The pronunciation in English letters under the key (ko/zh/ja build keys).
    var sound: String? = nil
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        // A tile never wraps inside a word: one line at its own width ("coffe/e" on Pro Max).
        VStack(spacing: 0) {
            Text(word).font(FZ.font(compact ? 16 : 17, .semibold))
            if let sound { Text(sound).font(FZ.font(13, .heavy)).opacity(0.8) }
        }
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(state == .on ? .white : state == .used ? .clear : FZ.C.ink)
            .padding(.horizontal, compact ? 13 : 18)
            .frame(minHeight: compact ? 40 : height)
            .background {
                switch state {
                case .normal: shape.fill(.white).background(shape.fill(FZ.C.keyShadow).offset(y: 1.5))
                case .used: shape.fill(FZ.C.keyUsed)
                case .on: FurFill(shape: shape).background(shape.fill(FZ.C.cobaltDeep).offset(y: 1.5))
                }
            }
    }
}

// MARK: - Badges, bubbles, icons

struct SourceBadge: View {
    let source: InferenceSource
    var body: some View {
        let shown: InferenceSource = source == .cloud && SharedFlags.showOnDeviceLabelAlways ? .onDevice : source
        let (label, icon, fill, ink): (String, String, Color, Color) = switch shown {
        case .onDevice: ("on-device", "iphone", FZ.C.ice, FZ.C.iceInk)
        case .cloud: ("cloud", "cloud", FZ.C.cloudFill, FZ.C.cloudInk)
        case .basicCheck: ("basic check", "checkmark", FZ.C.track, FZ.C.ink2)
        }
        HStack(spacing: 4) {
            Image(systemName: icon).font(FZ.sfFont(11, .bold))
            Text(label).font(FZ.T.micro)
        }
        .foregroundStyle(ink)
        .padding(.leading, 6).padding(.trailing, 8)
        .frame(height: 22)
        .background(fill, in: Capsule())
        .fixedSize()
        .accessibilityIdentifier("badge.\(source == .cloud ? "cloud" : label)")
    }
}

/// A privacy fact ("on-device", "cloud") as plain info text. Not an AI badge: no model answered here.
struct InfoLabel: View {
    let text: String
    var icon: String = "iphone"
    /// Icon only, for narrow rows (SE); VoiceOver still reads the text.
    var compact = false
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: icon).font(FZ.sfFont(11, .semibold))
            if !compact { Text(text).font(FZ.T.micro) }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(text)
        .foregroundStyle(FZ.C.iceInk)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(FZ.C.ice, in: Capsule())
        .fixedSize()
    }
}

/// Frizi speaks in a received bubble: frost, 22 pt radius, 6 pt bottom-left corner.
struct TildeBubble: View {
    let text: String
    var font: Font = FZ.T.caption
    var padding = EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12)
    var body: some View {
        Text(text).font(font).foregroundStyle(FZ.C.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(padding)
            .background(FZ.C.frost, in: UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: 6, bottomTrailingRadius: 22, topTrailingRadius: 22, style: .continuous))
    }
}

/// Duotone icon from the design set, rendered from build.py into App/Assets.xcassets.
struct FZIcon: View {
    let name: String
    var variant: String = ""
    var size: CGFloat = 24
    var body: some View {
        Image("icon.\(name)\(variant.isEmpty ? "" : "." + variant)").resizable().interpolation(.high).frame(width: size, height: size)
    }
}

struct IconBox: View {
    let name: String
    var variant: String = ""
    var bg: Color = .white
    var box: CGFloat = 40
    var icon: CGFloat = 22
    var radius: CGFloat = 13
    var body: some View {
        FZIcon(name: name, variant: variant, size: icon)
            .frame(width: box, height: box)
            .background(bg, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

struct Tick: View {
    var size: CGFloat = 28
    var body: some View {
        FurFill(shape: Circle())
            .overlay(BottomShade(shape: Circle(), color: Color(red: 18 / 255, green: 34 / 255, blue: 150 / 255).opacity(0.3), height: 2))
            .overlay(FZIcon(name: "check", variant: "white", size: size * 0.62))
            .frame(width: size, height: size)
    }
}

/// Strength bars (1 to 4).
struct StrengthBars: View {
    let level: Int
    var total = 4
    var size: CGFloat = 22
    var on: Color = FZ.C.cobalt
    var off: Color = Color(hex: 0xD3DDF5)
    var body: some View {
        HStack(alignment: .bottom, spacing: (size - CGFloat(total) * 4) / CGFloat(total - 1)) {
            ForEach(0..<total, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2).fill(i < level ? on : off)
                    .frame(width: 4, height: size * CGFloat(i + 1) / CGFloat(total))
            }
        }
        .frame(width: size, height: size, alignment: .bottom)
    }
}

/// Lower-case "frizi" in SF Pro Rounded Black with the tilde wave over the last "i".
struct Wordmark: View {
    var size: CGFloat = 34
    var color: Color = FZ.C.ink
    var body: some View {
        HStack(spacing: 0) {
            Text("friz")
            Text("\u{0131}")
                .overlay(alignment: .top) {
                    WordmarkTilde()
                        .stroke(LinearGradient(colors: [Color(hex: 0x4ED8FF), FZ.C.lilac], startPoint: .leading, endPoint: .trailing),
                                style: StrokeStyle(lineWidth: size * 0.056, lineCap: .round))
                        .frame(width: size * 0.3, height: size * 0.105)
                        .offset(x: -size * 0.03, y: size * 0.24)
                }
        }
        .font(.system(size: size, weight: .black, design: .rounded))
        .tracking(-0.035 * size)
        .foregroundStyle(color)
        .accessibilityElement().accessibilityLabel("frizi")
    }
}

/// The wordmark's tilde: `M4 9 C 9 1, 15 1, 20 7 S 31 13, 36 5` in a 40 x 14 box.
private struct WordmarkTilde: Shape {
    func path(in r: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x / 40 * r.width, y: r.minY + y / 14 * r.height) }
        var path = Path()
        path.move(to: p(4, 9))
        path.addCurve(to: p(20, 7), control1: p(9, 1), control2: p(15, 1))
        path.addCurve(to: p(36, 5), control1: p(25, 13), control2: p(31, 13))
        return path
    }
}

/// The Frizi app icon look: Frizi's glyph on cobalt deep.
struct AppGlyph: View {
    var size: CGFloat = 30
    var radius: CGFloat = 7
    var body: some View {
        Image("tilde.glyph").resizable().scaledToFit()
            .frame(width: size * 1.15)
            .offset(y: size * 0.12)
            .frame(width: size, height: size)
            .background(FZ.C.cobaltDeep)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// Section label above a card.
struct SectionLabel: View {
    let text: String
    var body: some View {
        Text(text).font(FZ.font(14, .bold)).foregroundStyle(FZ.C.ink3)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4)
    }
}

/// Text that stays on one line when it can: its own size, then one step smaller, and only then wraps.
/// SF Pro Rounded is a little wider than the design render, so lines that fit there broke early here.
struct OneLineText: View {
    let text: String
    let font: Font
    let smaller: Font
    var color: Color = FZ.C.ink
    /// A last one-line size for narrow phones (SE) before the text wraps.
    var smallest: Font? = nil
    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(text).font(font).lineLimit(1).fixedSize()
            Text(text).font(smaller).lineLimit(1).fixedSize()
            if let smallest { Text(text).font(smallest).lineLimit(1).fixedSize() }
            Text(text).font(font).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(color)
    }
}

/// Rebuilds its content when the text size changes, so every `FZ.font` is measured again (live Dynamic Type).
struct LiveTypeRoot<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var size
    @ViewBuilder let content: () -> Content
    var body: some View { content().id(size) }
}
