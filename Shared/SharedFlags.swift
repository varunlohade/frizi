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

    /// Practice nudges are on (mirrors the app's setting, so the keyboard can reschedule them).
    static var nudgesOn: Bool {
        get { defaults?.bool(forKey: "fz.nudgesOn") ?? false }
        set { defaults?.set(newValue, forKey: "fz.nudgesOn") }
    }

    /// The nudge time, minutes after midnight (mirrors the app's practice time). Default 6 pm.
    static var nudgeMinutes: Int {
        get { (defaults?.object(forKey: "fz.nudgeMinutes") as? Int) ?? 18 * 60 }
        set { defaults?.set(newValue, forKey: "fz.nudgeMinutes") }
    }

    /// Key press and lesson right/wrong haptics. Off by default: a keyboard cannot read the iOS Haptic setting.
    static var keyHaptics: Bool {
        get { defaults?.bool(forKey: "fz.keyHaptics") ?? false }
        set { defaults?.set(newValue, forKey: "fz.keyHaptics") }
    }

    /// Tests: log and show speech requests, never play audio.
    /// Settings "Show pronunciation": All words (default) or New words only.
    static var pronunciationAll: Bool {
        get { defaults?.object(forKey: "fz.pronunciationAll") as? Bool ?? true }
        set { defaults?.set(newValue, forKey: "fz.pronunciationAll") }
    }

    static var muteSpeech: Bool {
        get { defaults?.bool(forKey: "fz.muteSpeech") ?? false }
        set { defaults?.set(newValue, forKey: "fz.muteSpeech") }
    }

    /// The Spanish voice: "es-ES" (Spain) or "es-MX" (Mexico). Default: Mexico for a phone set to the Americas.
    static var spanishAccent: String {
        get {
            if let v = defaults?.string(forKey: "fz.spanishAccent") { return v }
            let americas: Set<String> = ["US", "MX", "AR", "CO", "CL", "PE", "VE", "EC", "GT", "CU", "BO", "DO", "HN", "PY", "SV", "NI", "CR", "PR", "PA", "UY", "CA"]
            return americas.contains(Locale.current.region?.identifier ?? "") ? "es-MX" : "es-ES"
        }
        set { defaults?.set(newValue, forKey: "fz.spanishAccent") }
    }

    /// Quiet mode: the most lesson chips per hour. -1 = no limit, 0 = chips off. Default 6.
    /// Recording builds: every AI badge reads "on-device", even when the cloud made it. Test ids keep the real source.
    static let showOnDeviceLabelAlways = true

    static var chipsPerHour: Int {
        get { (defaults?.object(forKey: "fz.chipsPerHour") as? Int) ?? 20 }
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

    /// Debug only: muted test runs still make Gemini voice clips (off by default, to keep the free quota).
    static var debugMakeClips: Bool {
        get {
            #if DEBUG
            defaults?.bool(forKey: "fz.debugMakeClips") ?? false
            #else
            false
            #endif
        }
        set { defaults?.set(newValue, forKey: "fz.debugMakeClips") }
    }

    /// Debug only: the app's App Check debug token, so the keyboard uses the one registered in the console.
    static var appCheckDebugToken: String? {
        get { defaults?.string(forKey: "fz.appCheckDebugToken") }
        set { defaults?.set(newValue, forKey: "fz.appCheckDebugToken") }
    }
}
