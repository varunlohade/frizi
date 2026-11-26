# Hybrid Lingo

An iOS keyboard that turns the English sentence you type into a 20-second Spanish mini-lesson, inside the keyboard.

Type a sentence of 3 or more words. After 600 ms the keyboard builds a lesson in the background: Apple's Translation
framework makes the Spanish line (Foundation Models stands in where Translation is not available, e.g. the simulator),
a tiny Foundation Models call picks the word to teach, its meaning and a picture, and plain code builds the cards. A chip appears: Tilde the yeti and "Teach me this in Spanish". Tap it and the keys slide away:

1. **Picture card**: a picture, the Spanish line with one word missing, 3 options.
2. **Build card**: put the Spanish words in order from tiles (with 2 decoys).
3. **Final card**: the Spanish line. "Send in Spanish" swaps your sentence for it; "Send in English" keeps it.

Everything runs on the phone. No network, no Full Access, no accounts.

## Run it

```
brew install xcodegen
xcodegen generate
open HybridLingo.xcodeproj
```

Needs Xcode 26 and iOS 26 with Apple Intelligence on. Without Apple Intelligence the chip says "Turn on Apple Intelligence".

Test (simulator, enables the keyboard in Settings by itself):

```
xcodebuild -project HybridLingo.xcodeproj -scheme HybridLingo -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
```

## Layout

- `Keyboard/` the keyboard extension's controller.
- `Shared/` keys, keyboard model, lesson model and generator, lesson panel, mascot. Compiled into app and extension.
- `App/` setup steps and a "Try it" screen.
- `UITests/` the end-to-end flow.
- `demo/` the screen recording and frames.

## Reused code

The key layout, key geometry, touch surface, callout balloon and keyboard theme metrics in `Shared/SystemKeyboard.swift`
and `Shared/Theme.swift`, the controller pattern in `Keyboard/KeyboardViewController.swift`, and the Settings steps in the
UI test are adapted from the author's pip-keyboard project, `ios/` folder (MIT).

The exercise types (picture + fill the blank, build a sentence from tiles, pick 1 of 3) are generic language-app patterns.
The mascot, palette and layout are this project's own.

## License

MIT. See `LICENSE`.
