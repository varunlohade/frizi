import Foundation

enum LessonSource: Equatable { case onDevice, cloud }

/// Small flags the app and the keyboard share through the App Group.
enum SharedFlags {
    private static var defaults: UserDefaults? { UserDefaults(suiteName: DeckStore.appGroup) }

    /// The owner said yes to cloud lessons on the one-time consent screen (non-AI phones only).
    static var cloudConsent: Bool {
        get { defaults?.bool(forKey: "fz.cloudConsent") ?? false }
        set { defaults?.set(newValue, forKey: "fz.cloudConsent") }
    }

    /// Debug only: act as if Apple Intelligence is not available, to test the cloud path in the simulator.
    static var forceNoAI: Bool {
        get {
            #if DEBUG
            defaults?.bool(forKey: "fz.debugForceNoAI") ?? false
            #else
            false
            #endif
        }
        set { defaults?.set(newValue, forKey: "fz.debugForceNoAI") }
    }

    /// Tests: log and show speech requests, never play audio.
    static var muteSpeech: Bool {
        get { defaults?.bool(forKey: "fz.muteSpeech") ?? false }
        set { defaults?.set(newValue, forKey: "fz.muteSpeech") }
    }

    /// Quiet mode: the most lesson chips per hour. -1 = no limit, 0 = chips off. Default 6.
    static var chipsPerHour: Int {
        get { (defaults?.object(forKey: "fz.chipsPerHour") as? Int) ?? 6 }
        set { defaults?.set(newValue, forKey: "fz.chipsPerHour") }
    }

    /// When chips were shown in the last hour (seconds since 1970), for quiet mode.
    static var chipTimes: [Double] {
        get { defaults?.array(forKey: "fz.chipTimes") as? [Double] ?? [] }
        set { defaults?.set(newValue, forKey: "fz.chipTimes") }
    }

    /// Debug only: make the keyboard's cloud lesson fail, to test the calm failure state.
    static var debugFailCloud: Bool {
        get {
            #if DEBUG
            defaults?.bool(forKey: "fz.debugFailCloud") ?? false
            #else
            false
            #endif
        }
        set { defaults?.set(newValue, forKey: "fz.debugFailCloud") }
    }

    /// Debug only: the keyboard makes on-device lessons with FoundationModels directly, not Firebase's SystemLanguageModel.
    static var debugKeyboardDirectFM: Bool {
        get {
            #if DEBUG
            defaults?.bool(forKey: "fz.debugKeyboardDirectFM") ?? false
            #else
            false
            #endif
        }
        set { defaults?.set(newValue, forKey: "fz.debugKeyboardDirectFM") }
    }

    /// Debug only: the keyboard's Firebase on-device engine throws, to test the FoundationModels fallback.
    static var debugFailFirebaseOnDevice: Bool {
        get {
            #if DEBUG
            defaults?.bool(forKey: "fz.debugFailFirebaseOnDevice") ?? false
            #else
            false
            #endif
        }
        set { defaults?.set(newValue, forKey: "fz.debugFailFirebaseOnDevice") }
    }

    /// Debug only: the app's App Check debug token, so the keyboard uses the one registered in the console.
    static var appCheckDebugToken: String? {
        get { defaults?.string(forKey: "fz.appCheckDebugToken") }
        set { defaults?.set(newValue, forKey: "fz.appCheckDebugToken") }
    }
}
