import SwiftUI
import UIKit

struct SetupHeader: View {
    let step: Int
    let title: String
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Keyboard setup, step \(step) of 3").font(FZ.font(14, .heavy)).foregroundStyle(FZ.C.cobalt)
            Text(title).fzTitle()
            OneLineText(text: subtitle, font: FZ.T.body, smaller: FZ.font(15, .medium), color: FZ.C.ink2, smallest: FZ.font(13.5, .medium))
        }
        .padding(.top, UIScreen.main.bounds.height < 700 ? 14 : 26)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

enum KeyboardStatus {
    /// True when the Frizi keyboard is in the user's keyboard list.
    /// Safe on real devices: never uses value(forKey:), which raises an uncatchable
    /// NSUnknownKeyException when an input mode has no "identifier" key (crash seen on iPhone 15).
    static var isAdded: Bool {
        let ours = "com.hybridlingo.app.keyboard"
        if let list = UserDefaults.standard.stringArray(forKey: "AppleKeyboards"), list.contains(where: { $0.contains(ours) }) {
            return true
        }
        let sel = NSSelectorFromString("identifier")
        return UITextInputMode.activeInputModes.contains { mode in
            guard mode.responds(to: sel), let id = mode.perform(sel)?.takeUnretainedValue() as? String else { return false }
            return id.contains(ours)
        }
    }
    static func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }
}

// MARK: - 08 Add the keyboard

struct KeyboardAddScreen: View {
    let next: () -> Void
    @Environment(\.scenePhase) private var phase
    private let steps: [(String, String, Bool)] = [("Settings", "gear", false), ("General", "gear", false), ("Keyboard", "keyboard", false),
                                                   ("Keyboards", "keyboard", false), ("Add New Keyboard...", "plus", true)]
    /// SE: shorter step rows, so the whole keyboard preview sits above "Open Settings".
    private var rowHeight: CGFloat { UIScreen.main.bounds.height < 700 ? 40 : 52 }
    var body: some View {
        StepScaffold {
            SetupHeader(step: 1, title: "Add the keyboard", subtitle: "It turns what you type into tiny \(Language.current.name) lessons.")
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                    HStack(spacing: 16) {
                        stepNumber(i + 1, last: false)
                        RoundedRectangle(cornerRadius: 7, style: .continuous).fill(s.2 ? Color(hex: 0x2F7CF6) : Color(hex: 0x8E8E93))
                            .frame(width: 30, height: 30)
                            .overlay(Image(systemName: s.1 == "gear" ? "gearshape.fill" : s.1 == "plus" ? "plus" : "keyboard").font(FZ.sfFont(15, .bold)).foregroundStyle(.white))
                        Text(s.0).font(FZ.T.bodyBold).foregroundStyle(FZ.C.ink).lineLimit(1).minimumScaleFactor(0.85)
                        Spacer(minLength: 4)
                        FZIcon(name: "chev", size: 20)
                    }
                    .frame(minHeight: rowHeight)
                    .overlay(alignment: .bottomLeading) {
                        DottedLine().stroke(FZ.C.iceLine, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [1, 4])).frame(width: 2, height: rowHeight - 30).offset(x: 12, y: (rowHeight - 30) / 2)
                    }
                }
                HStack(spacing: 16) {
                    stepNumber(6, last: true)
                    AppGlyph(size: 30)
                    Text("Frizi").font(FZ.T.bodyBold).foregroundStyle(FZ.C.cobalt)
                    Spacer()
                }
                .frame(minHeight: rowHeight)
            }
            .padding(.horizontal, 16).padding(.vertical, rowHeight < 52 ? 6 : 10)
            .background(FZ.C.frost, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.top, rowHeight < 52 ? 14 : 20)
            SectionLabel(text: "What you'll see when you type").padding(.top, rowHeight < 52 ? 14 : 24).padding(.bottom, 8)
            KeyboardStripPreview()
        } cta: {
            PillButton(title: "Open Settings") { KeyboardStatus.openSettings() }
        }
        .onChange(of: phase) { _, p in if p == .active, KeyboardStatus.isAdded { next() } }
    }

    private func stepNumber(_ n: Int, last: Bool) -> some View {
        Text("\(n)").font(FZ.font(14, .heavy)).foregroundStyle(last ? .white : FZ.C.ink3)
            .frame(width: 26, height: 26)
            .background { if last { FurFill(shape: Circle()) } else { Circle().fill(.white) } }
    }
}

private struct DottedLine: Shape {
    func path(in r: CGRect) -> Path { Path { p in p.move(to: CGPoint(x: r.midX, y: r.minY)); p.addLine(to: CGPoint(x: r.midX, y: r.maxY)) } }
}

/// The chip bar plus a key row, as the keyboard shows it.
/// Micro-animation 7: the chip rises 34 pt from the key row with a small overshoot; Frizi peeks up.
struct KeyboardStripPreview: View {
    @State private var up = false
    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                AppGlyph(size: 32, radius: 9)
                    .offset(y: up ? 0 : 20).opacity(up ? 1 : 0)
                    .animation(.spring(response: 0.52, dampingFraction: 0.62).delay(0.1), value: up)
                HStack(spacing: 8) {
                    Text("¿Nos vemos?").font(FZ.font(17, .heavy)).foregroundStyle(FZ.C.ink).lineLimit(1).fixedSize()
                    // The gloss gives way first; the chip always shows its whole label (N2).
                    Text("See you?").font(FZ.T.caption).foregroundStyle(FZ.C.ink3).lineLimit(1).layoutPriority(-1)
                    Spacer(minLength: 0)
                    TildeBadge(size: 30, animated: false)
                        .accessibilityElement()
                        .accessibilityLabel("Teach me this")
                }
                .padding(.leading, 12).padding(.trailing, 4)
                .frame(height: 38)
                .background(.white, in: Capsule())
                .background(Capsule().fill(FZ.C.keyShadow).offset(y: 1.5))
                .offset(y: up ? 0 : 34).opacity(up ? 1 : 0)
                .animation(.spring(response: 0.4, dampingFraction: 0.62), value: up)
            }
            .zIndex(0)
            HStack(spacing: 5) {
                ForEach(Array("qwertyuiop"), id: \.self) { c in
                    Text(String(c)).font(FZ.sfFont(17)).foregroundStyle(.black)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(.white, in: RoundedRectangle(cornerRadius: 6))
                        .background(RoundedRectangle(cornerRadius: 6).fill(FZ.C.keyShadow).offset(y: 1.5))
                }
            }
        }
        .padding(10)
        .background(Color(hex: 0xD3D6DE), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .task { try? await Task.sleep(for: .milliseconds(400)); up = true }
    }
}

// MARK: - 09 Full Access

struct KeyboardFullAccessScreen: View {
    let next: () -> Void
    @State private var pulse = false
    var body: some View {
        StepScaffold {
            SetupHeader(step: 2, title: "Allow Full Access", subtitle: "The keyboard needs it to save words to your deck.")
            VStack(spacing: 0) {
                HStack {
                    HStack(spacing: 4) { Image(systemName: "chevron.left").font(FZ.sfFont(17, .semibold)); Text("Keyboards") }
                        .foregroundStyle(Color(hex: 0x2F7CF6))
                    Spacer()
                }
                .overlay { Text("Frizi").font(FZ.sfFont(17, .semibold)) }
                .font(FZ.sfFont(17))
                .padding(.horizontal, 4).padding(.bottom, 12)
                VStack(spacing: 0) {
                    iosRow { AppGlyph(size: 30); Text("Frizi") }
                    Divider().padding(.leading, 16)
                    iosRow { Text("Allow Full Access") }
                        .overlay(alignment: .trailing) {
                            Capsule().stroke(FZ.C.cobalt, lineWidth: 3).frame(width: 70, height: 48).offset(x: 6)
                                .scaleEffect(pulse ? 1.06 : 1)
                                .animation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: pulse)
                        }
                }
                .background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .padding(14)
            .background(Color(hex: 0xF2F2F7), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.top, 20)
            Image(systemName: "arrow.up").font(FZ.sfFont(30, .semibold)).foregroundStyle(FZ.C.cobalt)
                .frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 32).padding(.top, 4)
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    IconBox(name: "shield", box: 44, icon: 24, radius: 14)
                    OneLineText(text: "Your typing stays on your phone", font: FZ.font(17, .heavy), smaller: FZ.font(15, .heavy), smallest: FZ.font(14, .heavy)).layoutPriority(1)
                }
                check("Lessons are made on your phone", label: InfoLabel(text: "on-device"))
                check("Passwords and card fields are skipped", label: nil)
                check("Long explanations, only if you ask", label: InfoLabel(text: "cloud", icon: "cloud"))
            }
            .padding(18)
            .background(FZ.C.frost, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.top, 12)
        } cta: {
            PillButton(title: "Open Settings") { KeyboardStatus.openSettings(); next() }
        }
        .onAppear { pulse = true }
    }

    private func iosRow<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        HStack(spacing: 12) {
            c()
            Spacer()
            MockSwitch()
        }
        .font(FZ.sfFont(17))
        .padding(.horizontal, 16).frame(minHeight: 50)
    }

    /// Plain info labels: they say where each kind of feature runs; no model answered here.
    /// The pill always keeps its word (N11): one line at a smaller size first, then the text wraps beside the pill.
    private func check(_ text: String, label: InfoLabel?) -> some View {
        ViewThatFits(in: .horizontal) {
            checkRow(text, FZ.T.caption, label)
            checkRow(text, FZ.font(13, .semibold), label)
            checkRow(text, FZ.T.caption, label, wrap: true)
        }
    }

    private func checkRow(_ text: String, _ font: Font, _ label: InfoLabel?, wrap: Bool = false) -> some View {
        HStack(spacing: 10) {
            Tick(size: 22)
            Text(text).font(font).foregroundStyle(FZ.C.ink2).lineLimit(wrap ? nil : 1)
                .fixedSize(horizontal: !wrap, vertical: true)
            Spacer(minLength: 4)
            if let label { label }
        }
    }
}

// MARK: - 10 Now type something

struct KeyboardTryScreen: View {
    let next: () -> Void
    @State private var text = ProcessInfo.processInfo.arguments.contains("-fzEmptyTry") ? "" : "I'm running late, see you at the café"
    @FocusState private var focused: Bool
    @State private var keyboardOn = KeyboardStatus.isAdded

    var body: some View {
        // While the keyboard is up, the Continue button hides: it would sit under the glass keyboard.
        StepScaffold(showCTA: !focused) {
            SetupHeader(step: 3, title: "Now type something", subtitle: "Anything you would text a friend.")
            if keyboardOn {
                HStack(spacing: 8) { Tick(size: 24); Text("Keyboard is on").font(FZ.T.bodyHeavy).foregroundStyle(FZ.C.iceInk) }
                    .padding(.leading, 8).padding(.trailing, 16).frame(minHeight: 40)
                    .background(FZ.C.ice, in: Capsule())
                    .padding(.top, 14)
            }
            TextField("Type here", text: $text, axis: .vertical)
                .font(FZ.T.bodySemibold)
                .focused($focused)
                .lineLimit(1...4)
                .padding(16)
                .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(FZ.C.cobalt, lineWidth: 2))
                .padding(4)
                .background(FZ.C.ice.opacity(0.6), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                .padding(.top, 14)
                .accessibilityIdentifier("tryit.field")
            HStack(alignment: .top, spacing: 12) {
                IconBox(name: "globe", variant: "grey", bg: FZ.C.frost, box: 32, icon: 20, radius: 10)
                (Text("Not seeing the bar? Hold the globe, then pick ") + Text("Frizi").fontWeight(.heavy).foregroundColor(FZ.C.ink2) + Text("."))
                    .font(FZ.T.caption).foregroundStyle(FZ.C.ink3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 12)
            // Frizi stands fully above the keyboard, next to his bubble; nothing is cut by the keyboard edge.
            // On short screens the keyboard leaves no room while typing, so the row steps aside (the chip explains itself).
            if !(focused && UIScreen.main.bounds.height < 700) {
            HStack(alignment: .bottom, spacing: 4) {
                (Text("See the bar? Tap ") + Text("Frizi").foregroundColor(Color(hex: 0xE8530A)) + Text("!"))
                    .font(FZ.T.bodyBold).foregroundStyle(FZ.C.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 12).padding(.horizontal, 16)
                    .background(FZ.C.frost, in: UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: 22, bottomTrailingRadius: 6, topTrailingRadius: 22))
                    .padding(.bottom, 22)
                Spacer(minLength: 0)
                TildeView(mood: .cheer, cut: .ns, size: 96)
            }
            .padding(.top, 14)
            }
        } cta: {
            PillButton(title: "Continue", action: next)
        }
        .onAppear { keyboardOn = KeyboardStatus.isAdded; focused = true }
        // The keyboard is another process: watch the shared progress log, and once a lesson
        // finishes here, close the keyboard and move on by ourselves (the Continue button hides while typing).
        .task {
            let start = ProgressStore.load().filter { $0.kind == .lessonDone }.count
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(700))
                if ProgressStore.load().filter({ $0.kind == .lessonDone }).count > start {
                    focused = false
                    try? await Task.sleep(for: .milliseconds(500))
                    next()
                    return
                }
            }
        }
    }
}

/// A flat "on" switch for the Settings illustration (not the live iOS 26 glass Toggle).
struct MockSwitch: View {
    var body: some View {
        Capsule().fill(Color(hex: 0x34C759)).frame(width: 51, height: 31)
            .overlay(alignment: .trailing) {
                Circle().fill(.white).frame(width: 27, height: 27).shadow(color: .black.opacity(0.15), radius: 4, y: 3).padding(2)
            }
            .accessibilityHidden(true)
    }
}
