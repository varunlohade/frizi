import SwiftUI

@main
struct HybridLingoApp: App {
    init() {
        FirebaseSetup.start()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-cloudProbe") { CloudProbe.run() }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            if ProcessInfo.processInfo.arguments.contains("-mascotSheet") {
                MascotSheetScreen()
            } else {
                HomeView()
            }
        }
    }
}

struct HomeView: View {
    @State private var tab = 0

    var body: some View {
        TabView(selection: $tab) {
            SetupView(tryIt: { tab = 1 })
                .tabItem { Label("Set up", systemImage: "list.number") }.tag(0)
            TryItView()
                .tabItem { Label("Try it", systemImage: "keyboard") }.tag(1)
        }
        .tint(Theme.Color.chili)
    }
}

struct SetupView: View {
    let tryIt: () -> Void
    private let steps = [
        "Open Settings › General › Keyboard › Keyboards.",
        "Tap Add New Keyboard. Pick Frizi.",
        "Turn on Apple Intelligence in Settings › Apple Intelligence & Siri.",
        "In any text field, hold the globe key and pick Frizi.",
        "Type an English sentence of 3 or more words. Tap the chip.",
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 14) {
                    Mascot(mood: .idle, size: 76)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Frizi").font(Theme.Font.rounded(30, .heavy)).foregroundStyle(Theme.Color.ink)
                        Text("Spanish from what you already type").font(Theme.Font.rounded(16, .medium)).foregroundStyle(Theme.Color.ink2)
                    }
                }
                .padding(.top, 24)
                ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(i + 1)").font(Theme.Font.rounded(15, .bold)).foregroundStyle(.white)
                            .frame(width: 30, height: 30).background(Theme.Color.tangerine, in: Circle())
                        Text(s).font(Theme.Font.rounded(17, .medium)).foregroundStyle(Theme.Color.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Text("No Full Access needed. Lessons run on this phone with Apple Intelligence. Nothing you type leaves the phone.")
                    .font(Theme.Font.rounded(14, .medium)).foregroundStyle(Theme.Color.ink2)
                Button(action: tryIt) {
                    Text("Try it").font(Theme.Font.rounded(18, .bold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Theme.Color.chili, in: Capsule())
                }
                .accessibilityIdentifier("setup.tryit")
            }
            .padding(.horizontal, 22)
        }
        .background(Theme.Color.cream.ignoresSafeArea())
    }
}

struct TryItView: View {
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Try it").font(Theme.Font.rounded(30, .heavy)).foregroundStyle(Theme.Color.ink)
            Text("Switch to the Frizi keyboard and type a sentence.")
                .font(Theme.Font.rounded(16, .medium)).foregroundStyle(Theme.Color.ink2)
            TextField("I'll be there tomorrow", text: $text, axis: .vertical)
                .font(Theme.Font.rounded(19, .medium))
                .autocorrectionDisabled()
                .padding(14)
                .background(Theme.Color.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.Color.cardEdge, lineWidth: 2))
                .accessibilityIdentifier("tryit.field")
            Spacer()
        }
        .padding(.horizontal, 22).padding(.top, 24)
        .background(Theme.Color.cream.ignoresSafeArea())
    }
}

/// Debug launch argument "-mascotSheet": the four mascot states side by side, for the demo PNG.
struct MascotSheetScreen: View {
    var body: some View {
        VStack { Spacer(); MascotSheet(); Spacer() }
            .frame(maxWidth: .infinity)
            .background(Theme.Color.cream.ignoresSafeArea())
    }
}
