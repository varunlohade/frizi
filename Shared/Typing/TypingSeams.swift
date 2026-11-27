import CoreGraphics
import Foundation

/// Seam: which key a tap meant. The default is Pip's TouchDecoder; another decoder (e.g. LatinIME's) can replace it.
@MainActor
protocol TouchDecoding: AnyObject {
    /// `word`: the current word before the cursor, lowercased. Nil keeps the key under the finger.
    func decode(_ p: CGPoint, keys: [TouchKey], word: String) -> TouchDecoder.Result?
}

/// Seam: suggestions, autocorrect and next-word guesses. The default is Pip's model plus Apple's UITextChecker
/// and UILexicon (AppleSuggestionEngine); another engine can replace it.
@MainActor
protocol SuggestionEngine: AnyObject {
    /// A UITextChecker-style language, e.g. "en_US". The keyboard sets it from its input language.
    var language: String { get set }
    /// Words the owner kept on purpose: never corrected again.
    var kept: Set<String> { get set }
    /// Contact names and text replacements, from UILexicon: what the owner types -> what goes in.
    func setLexicon(_ entries: [(input: String, text: String)])
    /// Loads whatever data the engine needs, once and lazily (called on the first touch).
    func prepare()
    /// The fix for a finished word, or nil to keep it. `taps`: each letter tap's likeliest keys, when known.
    func correction(for word: String, taps: [[TouchDecoder.Candidate]]?) -> String?
    /// The bar while a word is half typed.
    func suggestions(for word: String, taps: [[TouchDecoder.Candidate]]?) -> [Suggestion]
    /// The bar after a space: guesses for the next word.
    func nextWords(after before: String) -> [String]
    /// A word was finished: learn the pair that ends `before`.
    func learn(_ before: String)
}

/// The default decoder: Pip's TouchDecoder with the default engine's English letter model (none for other languages).
@MainActor
final class PipTouchDecoder: TouchDecoding {
    private let model: () -> LanguageModel?
    init(model: @escaping () -> LanguageModel?) { self.model = model }
    func decode(_ p: CGPoint, keys: [TouchKey], word: String) -> TouchDecoder.Result? {
        TouchDecoder.decode(p, keys: keys, word: word, model: model())
    }
}
