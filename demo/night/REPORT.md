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
