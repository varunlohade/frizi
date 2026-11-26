import FirebaseAuth
import FirebaseCore
import GoogleSignIn
import SwiftUI

/// The account: anonymous by default, Google when the owner chooses. Google is LINKED to the anonymous user,
/// so the uid (and anything stored under it) stays the same.
@MainActor
final class AccountStore: ObservableObject {
    @Published private(set) var email: String?
    @Published private(set) var isAnonymous = true
    @Published private(set) var busy = false
    @Published var message: String?

    private var handle: AuthStateDidChangeListenerHandle?

    init() {
        guard FirebaseSetup.isConfigured else { return }
        handle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor in
                self?.isAnonymous = user?.isAnonymous ?? true
                self?.email = user?.email
            }
        }
    }

    var signedInWithGoogle: Bool { !isAnonymous && email != nil }
    /// Google name when signed in, else "You".
    var displayName: String {
        guard FirebaseSetup.isConfigured, let u = Auth.auth().currentUser, !u.isAnonymous else { return "You" }
        return u.displayName ?? email?.split(separator: "@").first.map(String.init) ?? "You"
    }

    func continueWithGoogle() async {
        guard FirebaseSetup.isConfigured, let clientID = FirebaseApp.app()?.options.clientID else {
            message = "Google sign-in is not set up in this build."
            print("FRIZI_GOOGLE=failed reason=no clientID")
            return
        }
        guard let root = Self.topViewController() else { return }
        busy = true
        defer { busy = false }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        do {
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: root)
            guard let idToken = result.user.idToken?.tokenString else { throw AccountError.noIDToken }
            let credential = GoogleAuthProvider.credential(withIDToken: idToken, accessToken: result.user.accessToken.tokenString)
            if let user = Auth.auth().currentUser, user.isAnonymous {
                do {
                    let linked = try await user.link(with: credential)
                    print("FRIZI_GOOGLE=linked uid \(linked.user.uid)")
                } catch let error as NSError where error.code == AuthErrorCode.credentialAlreadyInUse.rawValue {
                    // This Google account already has a Frizi user: sign in to that one instead.
                    let signedIn = try await Auth.auth().signIn(with: credential)
                    print("FRIZI_GOOGLE=signed in to existing uid \(signedIn.user.uid)")
                }
            } else {
                let signedIn = try await Auth.auth().signIn(with: credential)
                print("FRIZI_GOOGLE=signed in uid \(signedIn.user.uid)")
            }
            message = nil
            // Restore the deck saved under this account (new phone, reinstall).
            await CloudSync.pull()
        } catch let error as NSError where error.domain == kGIDSignInErrorDomain && error.code == GIDSignInError.canceled.rawValue {
            print("FRIZI_GOOGLE=canceled")
        } catch {
            message = "Couldn't sign in with Google. Try again."
            print("FRIZI_GOOGLE=failed reason=\(error)")
        }
    }

    /// Sign out of Google, then start a fresh anonymous account so the app keeps working.
    func signOut() async {
        GIDSignIn.sharedInstance.signOut()
        do {
            try Auth.auth().signOut()
            let r = try await Auth.auth().signInAnonymously()
            print("FRIZI_GOOGLE=signed out; anonymous uid \(r.user.uid)")
        } catch {
            print("FRIZI_GOOGLE=sign out failed reason=\(error)")
        }
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
            ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController ?? scene?.windows.first?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }

    enum AccountError: Error { case noIDToken }
}
