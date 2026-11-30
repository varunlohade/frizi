import GoogleSignIn
import SwiftUI
import UserNotifications

@main
struct HybridLingoApp: App {
    @StateObject private var app = AppState()
    @StateObject private var account = AccountStore()
    @Environment(\.scenePhase) private var phase
    /// A frizi:// link from the keyboard's chip: "consent" or "fullaccess".
    @State private var keyboardLink: KeyboardLink?

    init() {
        FirebaseSetup.start()
        // Quiz buttons on Frizi's notifications are answered here, also with the app closed.
        UNUserNotificationCenter.current().delegate = NudgeAnswers.shared
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-cloudProbe") { CloudProbe.run() }
        OnDeviceProbe.run()
        // "-fzLessonDone": a finished keyboard lesson, as the keyboard records it (today's nudges go).
        // "-fzQuizSoon": the ladder's first quiz as a notification in 5 seconds, to try its answer buttons.
        if ProcessInfo.processInfo.arguments.contains("-fzQuizSoon") { Task { await AppState.quizSoon() } }
        if ProcessInfo.processInfo.arguments.contains("-fzLessonDone") { ProgressStore.append(ProgressEvent(kind: .lessonDone, date: Date(), word: "debug", xp: 5, seconds: 60)) }
        if ProcessInfo.processInfo.arguments.contains("-clipProbe") { Task { await VoiceClipMaker.probe() } }
        if ProcessInfo.processInfo.arguments.contains("-voiceProbe") {
            for l in Language.all { print("FRIZI_VOICE \(l.code) \(Speaker.plan("x", l, slow: false).label) better=\(Speaker.needsBetterVoice(l) ? "tip" : "no")") }
        }
        if let v = UserDefaults.standard.object(forKey: "fzForceNoAI") as? String {
            SharedFlags.forceNoAI = v == "1" || v == "YES"
            print("FRIZI_FORCE_NO_AI=\(SharedFlags.forceNoAI)")
        }
        if let v = UserDefaults.standard.object(forKey: "fzChipsPerHour") as? String { SharedFlags.chipsPerHour = v == "unlimited" ? -1 : Int(v) ?? 6 }
        // Tests pass "-fzMuteSpeech 1"; a normal launch turns sound back on, so a test run never leaves the app silent.
        SharedFlags.muteSpeech = (UserDefaults.standard.object(forKey: "fzMuteSpeech") as? String) == "1"
        SharedFlags.debugMakeClips = ProcessInfo.processInfo.arguments.contains("-fzMakeClips")
        if let v = UserDefaults.standard.object(forKey: "fzLanguage") as? String { Language.current = Language(code: v) }
        if let v = UserDefaults.standard.object(forKey: "fzFailCloud") as? String { SharedFlags.debugFailCloud = v == "1" }
        if let v = UserDefaults.standard.object(forKey: "fzKeyboardDirectFM") as? String { SharedFlags.debugKeyboardDirectFM = v == "1" } else { SharedFlags.debugKeyboardDirectFM = false }
        if let v = UserDefaults.standard.object(forKey: "fzFailFirebaseOnDevice") as? String { SharedFlags.debugFailFirebaseOnDevice = v == "1" } else { SharedFlags.debugFailFirebaseOnDevice = false }
        if let v = UserDefaults.standard.object(forKey: "fzCloudConsent") as? String { SharedFlags.cloudConsent = v == "1" || v == "YES" }
        // "-fzMastery reset" starts a beginner (no mastery, empty deck); "-fzKnown es:hola,sí" puts those words at mastered.
        if UserDefaults.standard.string(forKey: "fzMastery") == "reset" { MasteryStore.reset(); DeckStore.save([]); PathProgress.reset() }
        if let v = UserDefaults.standard.string(forKey: "fzKnown"), let colon = v.firstIndex(of: ":") {
            MasteryStore.set(v[v.index(after: colon)...].split(separator: ",").map(String.init), String(v[..<colon]), .mastered)
        }
        // "-fzPathDone 4": the starter unit of the current language has its first 4 lessons done (opens lesson 5).
        if let n = UserDefaults.standard.object(forKey: "fzPathDone") as? String, let done = Int(n), let unit = PathUnit.starter(Language.current) {
            for i in 0..<done { PathProgress.finish(unit.lang, unit.unit, lesson: i) }
        }
        // "-fzTripDone 2": the same for the trip unit (opens its lesson 3).
        if let n = UserDefaults.standard.object(forKey: "fzTripDone") as? String, let done = Int(n), let unit = PathUnit.trip(Language.current) {
            for i in 0..<done { PathProgress.finish(unit.lang, unit.unit, lesson: i) }
        }
        #else
        // Release: sound is always on. A debug test run on this phone may have left the shared mute flag set.
        SharedFlags.muteSpeech = false
        #endif
    }

    private var isWelcome: Bool { LaunchScreenArg.value.map { $0 == 1 } ?? (!app.onboarded && app.step == 1) }

    var body: some Scene {
        WindowGroup {
            LiveTypeRoot {
            Group {
                if ProcessInfo.processInfo.arguments.contains("-mascotSheet") {
                    MascotSheetScreen()
                } else if let screen = LaunchScreenArg.value {
                    LaunchScreenArg.view(for: screen)
                } else if app.onboarded {
                    MainView()
                } else {
                    OnboardingFlow()
                }
            }
            }
            .environmentObject(app)
            .environmentObject(account)
            .onOpenURL { url in
                if url.scheme == "frizi" { keyboardLink = KeyboardLink(rawValue: url.host() ?? ""); return }
                GIDSignIn.sharedInstance.handle(url)
            }
            .sheet(item: $keyboardLink) { link in
                switch link {
                case .consent: CloudConsentScreen { keyboardLink = nil }
                case .fullaccess: KeyboardFullAccessScreen { keyboardLink = nil }
                }
            }
            // The keyboard writes words and events while the app is away: read them again, then sync the deck.
            .onChange(of: phase) { _, p in
                guard p == .active else { return }
                app.reload()
                let deck = app.deck
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("-syncProbe") { Task { await CloudSync.probe(deck) }; return }
                #endif
                Task { await CloudSync.push(deck) }
                // The keyboard may have practised or missed days: the ladder again, then the agent's lines once a day.
                Task {
                    await app.refreshNudges()
                    #if DEBUG
                    let dump = ProcessInfo.processInfo.arguments.contains("-fzDumpNudge")
                    if dump { await AppState.dumpNudge() }
                    #endif
                    if app.nudgesOn { await TutorAgent.writeNudges(language: app.language, minutes: app.goalMinutes) }
                    #if DEBUG
                    if dump { await AppState.dumpNudge() }
                    #endif
                }
                Task { await VoiceClipMaker.fill(deck) }
            }
            // Light status bar text on the navy Welcome sky; dark everywhere else (the app is light-only).
            .preferredColorScheme(isWelcome ? .dark : .light)
        }
    }
}

/// The screens the keyboard's chip can open in the app.
enum KeyboardLink: String, Identifiable {
    case consent, fullaccess
    var id: String { rawValue }
}

/// Debug hook for screenshots and UI tests: `-fzScreen <number>` opens one design screen (01-19).
enum LaunchScreenArg {
    static var value: Int? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-fzScreen"), i + 1 < args.count else { return nil }
        return Int(args[i + 1])
    }

    @MainActor @ViewBuilder
    static func view(for screen: Int) -> some View {
        switch screen {
        case 14: MainView()
        case 15: QuizFlow(close: {})
        case 16: StreakFromEvents()
        case 17: MainView(path: [.deck])
        case 18: MainView(path: [.progress])
        case 19: MainView(path: [.profile])
        case 21: MainView(path: [.profile, .tutorLog])
        case 22: MainView(path: [.path])
        default: StepHost(step: screen)
        }
    }
}

private struct StepHost: View {
    let step: Int
    @EnvironmentObject var app: AppState
    var body: some View {
        OnboardingFlow().onAppear { app.step = step; app.onboarded = false }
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
