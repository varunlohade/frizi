# Typing (reused from Pip)

These files come from the owner's Pip keyboard (`~/pip-keyboard/ios/Shared/Typing/`, MIT License, Copyright (c) 2026 Varun Lohade).

| File | From Pip | Changes in Frizi |
|---|---|---|
| `TouchDecoder.swift` | as is | none |
| `NextWord.swift` | as is | none |
| `LanguageModel.swift` | as is | `bundled()` memory-maps the file and drops Pip's `CryptoWords` list |
| `KeyFeel.swift` | the haptics part only | Pip's `FieldKind`, `Accents`, `AccentPopup` and `WordRow` need Pip's own types and are left out |
| `en-words.txt` | as is | none (AOSP LatinIME en_US word list, Apache License 2.0, see the file header) |

How Frizi uses them: `KeyboardModel` decodes each letter tap with `TouchDecoder.decode` (keys never move on screen),
corrects a finished word with `TouchDecoder.correctWord` (gated by UITextChecker), fills the suggestion bar with
`LanguageModel.completions` and `NextWord.guesses`, and plays `SystemHaptics` on key press. The word list loads once,
lazily, off the main thread, on the first keystroke.
