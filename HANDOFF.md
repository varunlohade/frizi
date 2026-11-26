# Frizi handoff (junior-dev, 2026-11-27): for whoever takes over GOAL 2 B and H

**Build:** `xcodegen generate`, then `xcodebuild -project HybridLingo.xcodeproj -scheme HybridLingo -derivedDataPath build/dd -clonedSourcePackagesDirPath build/spm -skipPackagePluginValidation -skipMacroValidation`. Run `xcodegen` after adding any file. The gitignored `config/` holds GoogleService-Info.plist, Firebase.xcconfig (FZ_REVERSED_CLIENT_ID) and appcheck-debug-token.txt.

**Simulator and App Check:** use one simulator at a time and delete it when done (stop line: 6 GB free). The registered debug token is in `config/appcheck-debug-token.txt`.
- Pass it to the app: `SIMCTL_CHILD_AppCheckDebugToken=$(cat config/appcheck-debug-token.txt) xcrun simctl launch …`
- Pass it to tests: `TEST_RUNNER_AppCheckDebugToken=…`
- The app copies it into the App Group for the keyboard.
- Install the app (`simctl install`) before the first UI test on a fresh simulator, or Settings cannot find the keyboard.
- `simctl io screenshot` needs absolute paths.

**Where things live:**
- `App/AIRouter.swift`: routes 1-6. Route 5 (QuizGrader) tries cloud, then on-device, then a basic check, and keeps the fallback reason. The badge comes from `rawResponse.modelVersion`.
- `App/QuizMaker.swift`: route 4, questions from the deck.
- `Keyboard/CloudLesson.swift`: `FirebaseLesson`, the keyboard lesson. On-device uses SystemLanguageModel and may prefetch. Cloud uses Gemini, only after a tap.
- `Shared/KeyboardModel.swift`: chip rules, the automatic on-device-to-cloud fallback, saving words.
- `Shared/DeckStore.swift` (deck.json), `Shared/ProgressStore.swift` (events.json, stats), `Shared/SharedFlags.swift` (App Group flags), `Shared/Language.swift` (es/ko/zh/ja tokens and readings), `Shared/Speaker.swift`.
- `App/CloudSync.swift`: Firestore `users/{uid}/words/{lang}_{word}`. `App/AccountStore.swift`: Google sign-in linked to the anonymous user.
- `App/UI/*`: screens and tokens (`DesignSystem.swift`). `App/DemoData.swift` is used only by "Try the demo".

**Debug flags (app launch arguments):**
- `-fzScreen N` opens design screen 01-20.
- `-cloudProbe` makes one cloud call and one route-5 call. `-syncProbe` writes to Firestore and reads back.
- `-fzForceNoAI 1|0`, `-fzCloudConsent 1`, `-fzFailCloud 1`, `-fzChipsPerHour unlimited`, `-fzLanguage ko`, `-fzMuteSpeech 1`.
- `-fzFreeze` freezes screen 06. `-fzAutoCheck` and `-fzQuizPicked` drive the quiz. `-fzEmptyTry` empties the Try field. `-fzRange 1` opens the Progress Month tab.

**UI tests** (`UITests/LessonFlowUITests.swift`): testFullLesson, testCloudLesson, testCloudLessonFails, testCloudNeedsFullAccess, testChipRules, testGoogleSheetOpens, testLanguages. Use `TEST_RUNNER_SHOT_DIR` for screenshots.

**Section B (WIP, not compiled yet):** `App/TutorAgent.swift` has seven `FoundationModels.Tool` tools (getDeck, getRecentMistakes, saveWord, scheduleReview, pickNextLesson, explainMistake, setDailyPlan). It passes them to `generativeModelSession(model: hybrid, tools:)`, logs to tutor-log.json and saves plan.json. Still to do:
- Run `xcodegen` and fix compile errors.
- Call `TutorAgent.planToday` (Home "Plan my day" and on first open each day).
- Make QuizMaker.pick use `DailyPlan.load()?.words` first, and the nudge use `plan.nudge`.
- Add the Profile "Tutor log" screen.
- The keyboard "worth a lesson?" decision is not started.

**Known open items:**
- The X on the failed-lesson panel did not respond to the UI test's tap (3 tries). Check it by hand.
- On-device Foundation Models fail inside the keyboard on the simulator (`ModelManagerError 1026`); the keyboard switches to the cloud by itself. On-device in the keyboard has not been seen working on a real device.
- The graded-quiz screenshot once moved on to the streak screen with no tap. Check it.
- Japanese quiz reading (明日 あす vs あした): fixed in 916ea43 (word by word, keeps the saved reading). Re-check in H.
- SE: the first keyboard test run once timed out with no card (logs lost). Rerun.
- Dynamic Type is read at launch, not live.
- The real Google login needs the owner's phone; tests stop at the Google sheet.
- Keyboard memory with Firebase is 47-55 MB on the simulator.
