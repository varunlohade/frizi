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

    override func loadView() {
        let v = ClickInputView(frame: .zero, inputViewStyle: .keyboard)
        v.allowsSelfSizing = true
        inputView = v
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        lingoLog.notice("LINGO keyboard viewDidLoad available=\(LessonGenerator.isAvailable, privacy: .public) availability=\(String(describing: SystemLanguageModel.default.availability), privacy: .public) directFM=\(SharedFlags.debugKeyboardDirectFM, privacy: .public) memMB=\(physFootprintMB(), privacy: .public)")
        model.host = self
        model.hasFullAccess = { [weak self] in self?.hasFullAccess ?? false }
        model.cloudLesson = { try await FirebaseLesson.generate($0, onDevice: false) }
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

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        updateAppearance()
        model.textChanged()
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        updateAppearance()
        model.textChanged()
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
