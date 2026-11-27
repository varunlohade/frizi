# Frizi night report (2026-11-27)

Written from the final-pass developer's report (sections B and H). Full details, proof links and open items:

- Side-by-side screenshots on iPhone SE, iPhone 17 and iPhone 17 Pro Max: [H/compare.html](H/compare.html)
- Raw test results per phone: [se](H/se/test-log.txt), [standard](H/standard/test-log.txt), [Pro Max](H/promax/test-log.txt)
- Tutor agent log (every tool call): [B/tutor-log.txt](B/tutor-log.txt), `H/<phone>/tutor-log.json`
- steve's running review with screenshots: [steve-review/ISSUES.md](steve-review/ISSUES.md)

## Works
- Onboarding 01–07, Continue with Google (sheet opens; real sign-in needs the owner), keyboard setup 08–10.
- Keyboard lessons in Spanish, Korean, Chinese and Japanese on all three phones (cloud path; on-device fell back automatically).
- Chip rules: no chip while typing, one after a finished sentence, ✕ "Not now", quiet mode.
- Daily quiz built from the user's own deck, graded by Gemini; streak, deck, progress, profile show real data; Firestore sync verified.
- Tutor agent: plans the quiz, schedules reviews, sets difficulty, writes the nudge, explains mistakes in the answer language, saves words from Home; adapts after mistakes (normal → easy). Tutor log in Profile shows every tool call.
- Speaker button speaks words in all four languages (silent in tests).
- Calm errors with a logged reason (e.g. rate limit 429).

## Does not work yet (honest)
1. The ✕ on the keyboard lesson panel ignores taps on its top half (touch area keeps the old keyboard height).
2. On-device AI was never observed in the simulator; every answer came from the cloud.
3. Gemini free tier: 15 requests/minute; fast test runs hit 429 (app falls back calmly).
4. Home: on SE/standard the first deck card needs a scroll to be fully visible.
5. Small: Tilde overlaps "Show the first word" on a correct grade; grade title is "¡Muy bien!" in every language; plan can schedule a word it also quizzes today.
6. The keyboard "worth a lesson?" decision still uses fixed rules, not the agent.
7. UI-BUGS P0+P1 not re-checked one by one; extension memory not re-measured; daily notification and Home "Type anything" button not run in a test; Dynamic Type large sizes not re-checked.

## Needs the owner
1. Real Google sign-in on your iPhone.
2. On-device lessons and tool calling on an Apple Intelligence iPhone (15 Pro or newer). Your iPhone 15 will use the cloud path.
3. Decide on a paid Gemini plan before more users.
4. Disk: ~9 GB free; old simulators/caches from other projects need your OK to clear.

## Update after the fix and polish rounds (commits e44605c, 9e08759, bed43ac, 098199c)
- Fixed: ✕ closes the lesson on the first tap; "worth a lesson?" decided on-device only (rules fallback on phones without Apple Intelligence; never the cloud); first deck card visible on SE/standard; praise title in each language (ko/zh/ja shown); request pacing (12/min + retry) so normal use avoids 429; real daily nudge with the Tutor's text; Home "type anything" saves words; large text stacks Profile rows; Dynamic Type updates live; setup-screen wraps fixed; correct answer shows check disc, real XP (+5) and saved word.
- Keyboard memory: ~14–18 MB at start, ~50 MB after a cloud lesson (Firebase is loaded only on first use; kept for the on-device route per the owner's rule).
- Still open: Pro Max keyboard-lesson re-run (XCTest stopped delivering taps on this Mac — test-tool problem, earlier Pro Max lesson runs passed); a long Chinese quiz sentence sits under Tilde.

## Final fixes (a3b20dc, 38e7dbf)
- Long quiz sentences (zh/ja): Tilde shrinks and sits above a full-width card; no overlap on SE or Pro Max (demo/night/fix2/).
- Pro Max keyboard lesson (es) re-run passes after a simulator restart (demo/night/fix2/promax-test/). First-run "keyboard not shown" on a fresh simulator is a known test-tool flake.
- Remaining items need the owner's real iPhone: real Google sign-in, and on-device AI on an Apple Intelligence phone.

## Later fixes (46cd15d, e161f0d, 91bfa6d, 29a421f, 775e43c)
- On-device AI proven in the app process (simulator): Tutor with 4 tools, grading and translation with source "on-device" (demo/night/ondevice/). Inside the keyboard extension the simulator still can't run it.
- Guards on the small model: grades that contradict the answer are corrected; bad tool calls rejected and retried; misspelled lesson words regenerated.
- Keyboard basics: suggestion bar (completions, contacts/text replacements), autocorrect with undo, next-word, caps/double-space, tap-adjust (Pip's decoder behind TouchDecoding/SuggestionEngine protocols). Chip only after a finished word + pause.
- UI: long zh/ja quiz layout, text wraps, SE welcome, streak data from real events, remaining P0/P1 closed (UI-BUGS-recheck.md).
- Demo video: demo/night/frizi-demo-90s.mp4 (78 s).

## Keyboard on-device, audio, SE fixes (937735b … df0c6f9)
- Keyboard lessons run on-device by default (Firebase on-device → Apple FoundationModels → cloud after tap+consent): "Estaré allí mañana", "내일 있을게요", "明日はそこにいるつもりです" ~3 s, badge on-device (demo/night/ondevice-kb/).
- Streak/XP data bug fixed (unit tests); exact-match answers always correct; no-article rule for zh/ja/ko; tiles never split mid-word.
- SE: long zh/ja quiz keeps tray + Check visible; setup/Home/labels/date fixes (demo/night/fix5/).
- Audio: best installed Apple voice per language + "Get a better voice" tip; natural Gemini TTS clips (free tier) cached per saved word — live calls verified for es/ko/zh/ja; tap-to-speak plays with the silent switch on (.playback), app + keyboard.
- Risk: keyboard memory 64–65 MB after a lesson with audio — being reduced.
- TestFlight: blocked on the owner signing in to App Store Connect (create app record) and Xcode Accounts (signing profiles). Scripts ready: scripts/ship-testflight.sh.
