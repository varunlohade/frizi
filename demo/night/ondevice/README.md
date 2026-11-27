# On-device proof (app process, simulator)

Simulator: iPhone 17 Pro, iOS 26.4 (fresh), Mac with Apple Intelligence. Build: Debug, launch flag `-forceOnDevice`
(debug only: every app route uses Apple's on-device model; the cloud is never called).

- `SystemLanguageModel.default.availability` in the app: **available** (probe-log.txt, first line).
- In-app translation (route 3, `-onDeviceProbe`): model `apple-foundation-models-system-language-model`,
  "¡Nos vemos mañana en la reunión!" (probe-log.txt). Lesson generator: "Te llamaré maíana", key "llamaré".
- Tutor agent plan, on-device tool calling: run `plan-D268`, source "on-device", 4 tools:
  getDeck, getRecentMistakes, pickNextLesson, setDailyPlan (tutor-log.json, od-5/6/7 screenshots).
- Home "Type anything": on-device run `learn-74CE` with saveWord, answer "Quiero un café con leche" (od-2, od-5).
- Explain a mistake (from the demo run): on-device run `explain-D58E` with explainMistake and scheduleReview.
- Quiz grading: badge "on-device" on the question and the grade (od-4-graded.png).

Honest quality notes (on-device model, not routing):
- The grade said "yes" to the wrong answer "fun The" ("¡Muy bien!"), while its own reason says it is wrong.
- saveWord saved English words ("coffee = beverage", "milk = liquid") instead of Spanish ones.
- scheduleReview got wordId "1" instead of "el cine" ("Error: not in the deck").
- The probe lesson misspelled "mañana" as "maíana".
- In the KEYBOARD extension the on-device model still fails here (ModelManagerError 1026); that is unchanged.

Test: `UITests/OnDeviceProofUITests.swift` (passed). The App Check token line is removed from the log.

Demo video: `demo/night/frizi-demo-90s.mp4` (77.6 s, 496x1080, H.264, silent, 3 MB, captions burned in).
Recorded with `xcrun simctl io recordVideo` during `LessonFlowUITests/testDemoVideo`; long model waits are sped up
(up to 8x). Keyboard lessons in the video use the cloud (on-device fails in the keyboard here); Home, quiz, grade and
Tutor runs use `-forceOnDevice`. Onboarding screen 06 animates without end, so XCTest never sees it idle; the video
skips from 05 to 07.
