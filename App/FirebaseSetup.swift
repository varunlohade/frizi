import FirebaseAppCheck
import FirebaseAuth
import FirebaseCore
import Foundation

/// Firebase start-up: App Check (debug provider in Debug), FirebaseApp, anonymous Auth.
enum FirebaseSetup {
    /// False when config/GoogleService-Info.plist was not copied into the bundle.
    static private(set) var isConfigured = false

    static func start() {
        setvbuf(stdout, nil, _IOLBF, 0)
        guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else {
            print("FRIZI_FIREBASE=missing GoogleService-Info.plist; cloud routes are off")
            return
        }
        #if DEBUG
        AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
        #else
        AppCheck.setAppCheckProviderFactory(AppAttestFactory())
        #endif
        FirebaseApp.configure()
        isConfigured = true
        #if DEBUG
        if let app = FirebaseApp.app(), let debug = AppCheckDebugProvider(app: app) {
            print("FRIZI_APPCHECK_DEBUG_TOKEN=\(debug.currentDebugToken())")
            SharedFlags.appCheckDebugToken = debug.currentDebugToken()
        }
        #endif
        Task {
            do {
                let result = try await Auth.auth().signInAnonymously()
                print("FRIZI_AUTH=anonymous uid \(result.user.uid)")
            } catch {
                print("FRIZI_AUTH=failed \((error as NSError).userInfo)")
            }
        }
    }
}

#if !DEBUG
private final class AppAttestFactory: NSObject, AppCheckProviderFactory {
    func createProvider(with app: FirebaseApp) -> AppCheckProvider? { AppAttestProvider(app: app) }
}
#endif
