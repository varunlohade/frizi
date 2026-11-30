# Frizi

**Language lessons that live in your keyboard.** Frizi is an iOS keyboard that turns the sentence you are typing, in any
app, into a 10-second lesson in Spanish, Korean, Japanese or Chinese. Built for #BuildHybridAI with Firebase AI Logic
hybrid inference: Apple's on-device model first, Gemini in the cloud as the fallback.

**Try it on iPhone (iOS 26):** [TestFlight public link](https://testflight.apple.com/join/qnPfhKh2) ·
**Demo:** [devpost.com/software/frizi](https://devpost.com/software/frizi)

## What it does

- **Keyboard:** finish a sentence and Frizi, the blue mascot, appears at the end of the bar. Tap it: the keyboard teaches
  one word from your own sentence, asks twice (pick the meaning, fill the gap), then you are back in your chat.
  At most 4 cards; a wrong answer comes back once.
- **App:** a journey map with stars. The script first (Hangul, hiragana, pinyin), then a Trip unit (money, food, getting
  around, hotel, help), then a unit from the words you saved. Daily quiz, streak, word deck.
- **Practice texts:** a Tutor agent writes a week of reminders ahead of time. Each one teaches a word; some carry a quiz
  you answer from the lock screen. Practising moves the whole ladder to tomorrow.

## Hybrid AI

- `App/AIRouter.swift` builds `.hybridModel(primary: SystemLanguageModel.default, secondary: gemini)` with Firebase AI
  Logic; each reply's `modelVersion` tells which model answered.
- `Keyboard/CloudLesson.swift`: one structured call per lesson (translation, key words, readings), checked by
  `Shared/OutputGuard.swift`. The cloud path runs only after a tap and one-time consent; typing alone sends nothing.
- `App/TutorAgent.swift`, `App/TutorNudges.swift`: tool-calling agent (Foundation Models tools on-device, Gemini function
  calling in the cloud).

## Run it

```
brew install xcodegen
xcodegen generate
open HybridLingo.xcodeproj
```

Needs Xcode 26 and iOS 26. Firebase config is not in the repo: add your own `config/GoogleService-Info.plist` and
`config/Firebase.xcconfig` (gitignored). Without Firebase, on-device lessons still work on Apple Intelligence devices.

Tests (simulator; the UI tests enable the keyboard in Settings by themselves):

```
xcodebuild -project HybridLingo.xcodeproj -scheme HybridLingo -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test
```

## Layout

- `Keyboard/` the keyboard extension's controller and cloud lesson.
- `Shared/` keys, keyboard model, lesson plan, lesson cards (`Shared/Cards/`), nudge ladder, mascot. In app and extension.
- `App/` onboarding, home, quiz, journey map and Path data (`App/Path/*.json`), Tutor agent.
- `UnitTests/`, `UITests/` unit and end-to-end tests.
- `demo/` screenshots.

## Reused code

The key layout, key geometry, touch surface, callout balloon and keyboard theme metrics in `Shared/SystemKeyboard.swift`
and `Shared/Theme.swift`, the controller pattern in `Keyboard/KeyboardViewController.swift`, and the Settings steps in the
UI test are adapted from the author's pip-keyboard project, `ios/` folder (MIT).

## License

MIT. See [`LICENSE`](LICENSE).
