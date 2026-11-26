# Frizi v5: status of demo/v3/UI-BUGS.md after pass D

Checked on three iOS 26.4 simulators: iPhone SE 3rd gen (375 x 667), iPhone 16 Pro (402 x 874) and iPhone 17 Pro Max (440 x 956). Screenshots are in `demo/v5/<device>/`, keyboard shots are in `demo/v5/keyboard/<device>/`, and largest-text shots are in `demo/v5/largest-text/`. Side by side: `demo/v5/compare.html`.

Legend: **fixed** · **partly** · **not fixed** · **n/a** (not our UI, or intended).

## Owner screenshot items (screen 10)

| Item | Status | How |
|---|---|---|
| Wave bar drawn in the status bar | fixed | The header is a top safe-area inset in OnboardingFlow and QuizFlow. |
| Orange "Tap to try that lesson again" chip | fixed | The chip is ice with Tilde's think face: "Couldn't make a lesson. Tap to retry". The cause (`ModelManagerError 1026`, on-device model in the keyboard) is logged. An on-device failure now switches to the cloud by itself. |
| "Learn it" vs "Teach me this" | fixed | The app copy, the 08 preview and the chip all say "Teach me this". |
| Tilde cut by the keyboard | fixed | Tilde (96 pt) stands next to his bubble, above the keyboard. |
| Blue band under the keyboard | fixed | The Continue CTA hides while the field is focused, so nothing sits under the glass keyboard. |
| Tall text field | fixed | `lineLimit(1...4)`, padding 16. |
| Lesson grows the keyboard and pushes the title under the status bar | fixed | Lesson height = keys + 56 pt, at most half the screen. |
| Old warm lesson panel (orange/red) | fixed | Frizi tokens: cobalt fur buttons, tilde-wave progress, key tiles, ice "¡Bien!" sheet, coral only for a wrong pick. |

## Section 1: top P0s

| # | Screen | Status | Note |
|---|---|---|---|
| 1 | 07 bubble truncates | fixed | `TildeBubble` wraps (`fixedSize(vertical:)`). |
| 2 | 09 badges truncate | fixed | Labels are plain info text with `fixedSize()`; the text wraps. |
| 3 | 10 wider than the phone | fixed | No `fixedSize()` on the long bubble. |
| 4 | 01 dark status bar | fixed | The color scheme is dark only while Welcome shows. |
| 5 | 01 SE text on the CTA | fixed | The scene scales into the space above the text and buttons. |
| 6 | 05/07/08/13 overflow on SE | fixed | StepScaffold scrolls; the CTA is a bottom inset. |
| 7 | 06 low and overflowing | fixed | Scaled halo and Tilde, scroll, footer inset. |
| 8 | 15 SE overflow | fixed | Scroll and header inset; the tray hides under the grade sheet. |
| 9 | 16 SE overflow | fixed | Scroll, scaled Tilde and numeral, CTA inset. |
| 10 | 10 chip bar and "Keyboard is on" missing | fixed in tests | The UI test adds the Frizi keyboard; the keyboard-open shots show both. |
| 11 | 14 bar covers the deck | fixed | `safeAreaInset(edge: .bottom)`, opaque white. |
| 12 | 17 bar covers the last row | fixed | The same inset; the Review button is never squeezed. |

## Section 2: root causes

| RC | Status |
|---|---|
| RC1 no scroll | fixed |
| RC2 absolute positions | fixed for Welcome, Plan loading and Streak; the 07 chart still uses a fixed 150 pt height (P2). |
| RC3 sizing priorities | fixed |
| RC4 no Dynamic Type | partly: every font scales through `FZ.font` (UIFontMetrics), so it reads the setting at launch, not live. Fixed row heights are now minimums. |
| RC5 native wraps differ | partly: copy is unchanged; lines still wrap a little earlier than the web render. |
| RC6 forced light, status bar, glass | fixed for Welcome, the 09 switch and the bars; Profile keeps the live iOS 26 Toggles (intended). |
| RC7 floating bars | fixed |
| RC8 quiz progress from 0 | fixed |

## Section 3: per screen (P1 unless noted)

- 01 snow dots (P2): fixed. Wordmark tilde (P2): not fixed. Tilde size (P2): fixed. Body line height (P2): fixed.
- 02 subtitle wraps: not fixed (RC5). Wave starts as a hump (P2): not fixed. Row shadow (P2): fixed (lighter).
- 03 title wrap: n/a (RC5).
- 04 SE overflow: fixed.
- 05 SE tiles: fixed (minHeight 132). "Edit" inset (P2): not fixed.
- 06 "68%" size: fixed (body). Rows wrap: not fixed (RC5). Halo size (P2): fixed.
- 07 truncation and SE overflow: fixed. "27" alone on a line: fixed. Chart shape (P2): not fixed.
- 08 SE overflow: fixed. Subtitle wrap: not fixed (RC5).
- 09 truncation: fixed. Title wrap: not fixed (RC5). Glass toggles: fixed (flat mock switch).
- 10 width overflow, nav jump: fixed. Caret in the screenshot (P2): n/a.
- 13 SE overflow: fixed. Date style (P2): not fixed.
- 14 bar covers the deck: fixed. Bar grey glass: fixed (white). Hero radius 22, no fixed title: fixed. Hero shadow (P2): fixed. Accessibility sizes: fixed (Tilde steps out).
- 15 SE overflow: fixed. Progress from 0: fixed. Badge before grading: n/a (canned question, no inference source). Spanish line spacing: fixed (6).
- 15 graded: Tilde chopped: fixed (behind the sheet; hidden on SE). Tray peeking: fixed. Check disc / +10 XP / saved word: not fixed. Long text cap (P2): not fixed.
- 16 SE overflow: fixed. "day streak!" size: fixed (title 24). Letters drifting to the edges: fixed (relative positions). Sparkle strokes: not fixed.
- 17 bar: fixed. Segmented size: fixed (14 heavy). Review button inset: fixed.
- 18 segmented: fixed. Row height (P2): fixed (min 54). Dashed legend (P2): not fixed.
- 19 toggles: n/a (live controls). Row height (P2): fixed.

## Section 4: token drift

- KeyTile 52 vs 46 (P2): not fixed.
- Hero radius 28: fixed (22).
- Badge icons 11 pt: fixed (12).
- `bodyHeavy` token: fixed (added and used).
- Line heights: partly (body copy on Welcome only).

## Still open (found in this pass)

- The X on a failed lesson panel does not respond to the UI test's tap. I tried three times: a centre tap, a lower-edge tap and a smaller lesson height. The panel text is calm and correct. This needs a manual check on a device.
- The on-device model does not run inside the keyboard on this simulator (`ModelManagerError 1026`). The keyboard now switches to the cloud by itself, but the on-device lesson has not been seen working in the keyboard.
- At the largest text size, long screens scroll as designed. The Home hero is readable, but very long words can still wrap mid-card.
