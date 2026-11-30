import Combine
import FoundationModels
import SwiftUI
import UIKit

/// The input view adopts UIInputViewAudioFeedback, so key clicks follow the owner's Keyboard Clicks setting.
final class ClickInputView: UIInputView, UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
}

final class KeyboardViewController: UIInputViewController, TextHost {
    private let model = KeyboardModel()
    private var heightConstraint: NSLayoutConstraint?
    private var bag: AnyCancellable?
    /// The SwiftUI view, so deinit can take it out: iOS keeps the old input view, and with it the whole view graph
    /// and model, after each keyboard closes (about 2 MB per session).
    private var hostingView: UIView?

    override func loadView() {
        let v = ClickInputView(frame: .zero, inputViewStyle: .keyboard)
        v.allowsSelfSizing = true
        inputView = v
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        #if !DEBUG
        // Release: sound is always on, even if the app was not opened since a debug test muted it.
        SharedFlags.muteSpeech = false
        #endif
        lingoLog.notice("LINGO keyboard viewDidLoad available=\(LessonGenerator.isAvailable, privacy: .public) availability=\(String(describing: SystemLanguageModel.default.availability), privacy: .public) directFM=\(SharedFlags.debugKeyboardDirectFM, privacy: .public) memMB=\(physFootprintMB(), privacy: .public)")
        model.host = self
        model.hasFullAccess = { [weak self] in self?.hasFullAccess ?? false }
        model.openApp = { [weak self] in self?.openApp($0) }
        model.cloudLesson = { try await FirebaseLesson.generate($0, onDevice: false) }
        model.makeClips = { FirebaseLesson.makeClips(for: $0) }
        // On-device chain: Firebase's SystemLanguageModel, then FoundationModels directly; the cloud comes after (tap-only).
        // Debug "-fzKeyboardDirectFM 1" forces FoundationModels directly.
        let engines: [OnDeviceAsker] = SharedFlags.debugKeyboardDirectFM ? [DirectFMAsker()] : [FirebaseOnDeviceAsker(), DirectFMAsker()]
        model.onDeviceLesson = { try await OnDeviceLesson.chain($0, engines, timeout: .seconds(9)) }
        model.worthLesson = SharedFlags.debugKeyboardDirectFM ? nil : { try await FirebaseLesson.worthLesson($0) }
        // Contact names and the owner's text replacements, loaded once for the keyboard's life.
        requestSupplementaryLexicon { [weak self] lexicon in
            self?.model.speller.setLexicon(lexicon.entries.map { ($0.userInput, $0.documentText) })
        }
        let hosting = UIHostingController(rootView: KeyboardView(model: model))
        hosting.view.translatesAutoresizingMaskIntoConstraints = false
        hosting.view.backgroundColor = .clear
        // SwiftUI's ideal width must never push the self-sizing input view wider than the screen.
        hosting.view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        hosting.view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let height = hosting.view.heightAnchor.constraint(equalToConstant: Theme.SystemKeyboard.height)
        addChild(hosting)
        view.addSubview(hosting.view)
        NSLayoutConstraint.activate([
            hosting.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hosting.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hosting.view.topAnchor.constraint(equalTo: view.topAnchor),
            hosting.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            height,
        ])
        hosting.didMove(toParent: self)
        hostingView = hosting.view
        heightConstraint = height
        // The lesson needs more room than the keys. @Published sends before the change, so read the new value.
        bag = model.$flow.map { $0 != nil }.removeDuplicates().sink { [weak self] open in
            guard let self else { return }
            if open {
                self.heightConstraint?.constant = Theme.SystemKeyboard.lessonHeight
                UIView.animate(withDuration: 0.35, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0) {
                    self.view.superview?.layoutIfNeeded()
                }
            }
            // Closing: the height drops in afterClose, once the panel is hidden.
        }
        model.afterClose = { [weak self, weak hosting] in
            guard let self else { return }
            self.heightConstraint?.constant = Theme.SystemKeyboard.height
            hosting?.view.setNeedsLayout()
            hosting?.view.layoutIfNeeded()
            self.view.setNeedsLayout()
            self.view.layoutIfNeeded()
        }
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (vc: KeyboardViewController, _) in vc.updateAppearance() }
    }

    deinit {
        let v = hostingView
        DispatchQueue.main.async { v?.removeFromSuperview() }
        lingoLog.notice("LINGO keyboard deinit memMB=\(physFootprintMB(), privacy: .public)")
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let w = view.bounds.width - view.safeAreaInsets.left - view.safeAreaInsets.right
        if w > 0, model.inputWidth != w {
            lingoLog.notice("LINGO keyboard width=\(w, privacy: .public) bounds=\(self.view.bounds.width, privacy: .public) screen=\(self.view.window?.windowScene?.screen.bounds.width ?? 0, privacy: .public)")
            model.inputWidth = w
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        updateAppearance()
        model.textChanged()
        lingoLog.notice("LINGO keyboard appear memMB=\(physFootprintMB(), privacy: .public)")
        // Cloud-path phone, Full Access and consent on: start Firebase and App Check now (no text is sent).
        if !LessonGenerator.isAvailable, hasFullAccess, SharedFlags.cloudConsent { FirebaseLesson.warmUp() }
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        updateAppearance()
        model.textChanged()
    }

    /// Keyboards have no openURL: walk the responder chain to the host's UIApplication and call its
    /// open(_:options:completionHandler:) by selector (the Swift method is marked unavailable in extensions).
    private func openApp(_ url: URL) {
        let sel = NSSelectorFromString("openURL:options:completionHandler:")
        var r: UIResponder? = self
        while let x = r {
            if x is UIApplication, x.responds(to: sel) {
                typealias Open = @convention(c) (AnyObject, Selector, NSURL, NSDictionary, (@convention(block) (Bool) -> Void)?) -> Void
                let open = unsafeBitCast(x.method(for: sel), to: Open.self)
                open(x, sel, url as NSURL, NSDictionary(), { ok in lingoLog.notice("LINGO openApp \(url.absoluteString, privacy: .public) ok=\(ok, privacy: .public)") })
                return
            }
            r = x.next
        }
        lingoLog.error("LINGO openApp: no UIApplication in the responder chain")
    }

    private func updateAppearance() {
        switch textDocumentProxy.keyboardAppearance ?? .default {
        case .dark: model.isDark = true
        case .light: model.isDark = false
        default: model.isDark = traitCollection.userInterfaceStyle == .dark
        }
    }

    // MARK: TextHost

    var contextBeforeInput: String? { textDocumentProxy.documentContextBeforeInput }
    var needsGlobeKey: Bool { needsInputModeSwitchKey }
    var allowsLesson: Bool {
        let p = textDocumentProxy
        if p.isSecureTextEntry == true { return false }
        let blocked: [UIKeyboardType] = [.numberPad, .phonePad, .decimalPad, .asciiCapableNumberPad, .numbersAndPunctuation,
                                         .namePhonePad, .emailAddress, .URL, .webSearch]
        let searchReturn: [UIReturnKeyType] = [.search, .google, .yahoo]
        let blockedContent: [UITextContentType] = [.oneTimeCode, .password, .newPassword, .creditCardNumber, .telephoneNumber,
                                                   .emailAddress, .URL, .username]
        return !blocked.contains(p.keyboardType ?? .default)
            && !searchReturn.contains(p.returnKeyType ?? .default)
            && !(p.textContentType.map { blockedContent.contains($0) } ?? false)
    }
    var returnIsSend: Bool { textDocumentProxy.returnKeyType == .send }
    var suggestionsAllowed: Bool {
        let p = textDocumentProxy
        if p.isSecureTextEntry == true || p.autocorrectionType == .no { return false }
        let blocked: [UIKeyboardType] = [.numberPad, .phonePad, .decimalPad, .asciiCapableNumberPad, .namePhonePad, .emailAddress, .URL]
        let blockedContent: [UITextContentType] = [.oneTimeCode, .password, .newPassword, .creditCardNumber, .emailAddress, .URL, .username]
        return !blocked.contains(p.keyboardType ?? .default) && !(p.textContentType.map { blockedContent.contains($0) } ?? false)
    }
    var autocorrectAllowed: Bool {
        suggestionsAllowed && textDocumentProxy.spellCheckingType != .no && textDocumentProxy.keyboardType != .webSearch
    }
    var autocapitalization: UITextAutocapitalizationType { textDocumentProxy.autocapitalizationType ?? .sentences }
    var inputLanguage: String? { textInputMode?.primaryLanguage ?? primaryLanguage }
    func insert(_ text: String) { textDocumentProxy.insertText(text) }
    func deleteBackward() { textDocumentProxy.deleteBackward() }
    func nextKeyboard() { advanceToNextInputMode() }
    func playClick() { UIDevice.current.playInputClick() }
}
