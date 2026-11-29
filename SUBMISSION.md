# Frizi: learn a language from what you already type

**Tagline:** A keyboard that turns your own texts into 20-second Korean, Japanese, Chinese, or Spanish lessons. It runs on-device first and falls back to the cloud.

## Inspiration
Language apps ask you to set aside time, and most of us don't. We already type all day, in Messages, WhatsApp, and Notes. So we asked one question: what if the sentence you're writing right now became the lesson? Learning feels different when the words are your own. A word you meant to say tonight sticks better than "the apple is red."

## What it does
- **Frizi is a full iPhone keyboard.** It works in any app and keeps normal suggestions, autocorrect, and tap correction.
- **Finish a sentence, and a small orange flame appears in the bar.** Tap it, and the keyboard turns into a short lesson built from your sentence:
  1. **New word:** a picture, the word in its own script, English-letter pronunciation (내일 · *naeil*, with 내 *nae* · 일 *il*), the meaning, and natural audio.
  2. **Recognize, then recall:** tap the meaning, then pick or build the word. Every answer is spoken out loud.
  3. **Sentence:** once you know the words, you build the whole line from tiles, then tap **Send in Korean**.
- **Frizi never tests you on something it hasn't taught you.** Each word moves through five stages: new, seen, recognized, recalled, mastered. Spaced review brings words back after 1, 3, 7, and 14 days.
- **The app has a Duolingo-style path.** It starts with the script: Hangul letters, hiragana, or pinyin and tones. Exercises include "What sound does this make?" and "Build the character" (ㅁ + ㅓ = 머). After that comes a unit made from your own saved words.
- **Tilde**, our yeti mascot, cheers you on. A daily quiz, a streak, and a word deck sync across devices.
- **Four languages:** Spanish, Korean, Japanese, and Chinese.

## How we built it: hybrid by design
- **On-device first.** On iPhones with Apple Intelligence, lessons come from the on-device model through **Firebase AI Logic's hybrid inference** (`SystemLanguageModel`). In that path, your sentence never leaves the phone.
- **Cloud fallback, with consent.** Phones without Apple Intelligence, like our test iPhone 15, use **Gemini (gemini-3.5-flash-lite)** through Firebase AI Logic. Your text goes to the cloud only after you tap the flame, and only if you've agreed to it once. Typing alone sends nothing.
- **Every lesson shows where it ran.** A small *on-device* or *cloud* badge comes from the source the SDK reports, not from what we asked for.
- **One structured cloud call per lesson.** The call returns the translation, key words, glosses, readings, and a picture key as one JSON object. An output guard checks it before anything reaches the screen. Word tiles and decoys are built on the phone.
- **A Tutor agent with tools:** `getDeck`, `getRecentMistakes`, `saveWord`, `scheduleReview`, `pickNextLesson`, `explainMistake`, and `setDailyPlan`. It plans your daily quiz and explains mistakes, through Gemini function calling or Foundation Models tools. You can read its tool log in Profile.
- **Firebase stack:**
  - AI Logic (hybrid plus cloud)
  - App Check (App Attest in the app, DeviceCheck in the keyboard, because Apple doesn't allow App Attest in keyboard extensions)
  - Anonymous Auth upgraded with Google Sign-In
  - Firestore for the word deck (owner-only rules; typed sentences are never stored)
- **Script readings** come from Apple's `NLTokenizer` and `CFStringTransform`, on the device. Audio uses cached Gemini TTS clips, with the best installed Apple voice as a fallback.
- **SwiftUI**, a custom keyboard extension, and an App Group to share data between the app and the keyboard.

## Challenges we ran into
- **Keyboard extensions are tight.** iOS kills them at a low memory limit. We cut the word model from 7.3 to 2.8 MB, found and fixed a leak where each closed keyboard kept its old screen alive, and now measure memory across repeated lessons.
- **App Attest isn't allowed in keyboard extensions.** Our first real-device builds failed silently. We switched the keyboard to DeviceCheck, and every failed lesson now shows a reason code.
- **Speed.** The first cloud version chained several requests and took about 6 seconds. Now the panel opens on touch-down, Firebase and the App Check token warm up when the keyboard appears (no text sent), and one structured call brings the lesson in about 1.3 seconds (simulator, median of 5).
- **Teaching, not just translating.** Our first Korean lessons asked beginners to build sentences in a script they couldn't read. We rebuilt the lesson flow so it introduces before it tests, and shows English-letter pronunciation on every word.

## Accomplishments we're proud of
- It works on a real iPhone 15 through TestFlight, in any app.
- One keyboard teaches four languages with three different scripts.
- On-device inference is the default, and the privacy story holds: nothing leaves the phone until you tap.

## What we learned
- Hybrid inference is a product decision, not just an API setting. Users need to see where their words go.
- Extension limits (memory, App Attest) shape the whole architecture.
- Good language teaching follows a simple rule: show it, hear it, recognize it, then use it.

## What's next for Frizi
- Longer courses per language, plus listening and speaking exercises.
- An App Store launch, then Android with Gemini Nano on-device.
- More languages, and lessons for groups and families.

## Built with
Swift, SwiftUI, iOS keyboard extension, Firebase AI Logic (hybrid inference), Apple Foundation Models, Gemini, Gemini TTS, Firebase App Check, Firebase Auth, Google Sign-In, Cloud Firestore, Natural Language framework, XcodeGen

## Links
- Video: (90-second demo, upload to YouTube: `demo/night/frizi-demo-90s.mp4`)
- Code: (GitHub repo, waiting for owner's yes)
- Try it: TestFlight (public link, if the owner wants one)
