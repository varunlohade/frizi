# UI-BUGS re-check (70 items) against latest screenshots — 2026-11-27 night

Counts: P0 14 fixed / 1 open; P1 18 fixed / 5 open / 1 can't tell; P2 13 fixed / 15 open / 3 can't tell. Total 45 fixed, 21 open, 4 can't tell.

## Still open — to fix next
P0
- #45 + N3: quiz with a long ja/zh sentence — word tray falls below the fold on SE (Stuck? hint gone); on Pro Max the 4th tray row is cut by Check.
P1
- #10 03 title wraps "do / you know?" (standard)
- #19 06 rows wrap ("Spanish, from / common words", "Evening nudges at / 8:30 pm") on standard/SE
- #26 08 subtitle wraps on SE
- #29 09 card title/subtitle wrap early on SE/standard
- #57 16 streak sparkle strokes + snow dots missing
- N1 SE welcome: headline sits on an opaque white rectangle cutting the snow hill
- N2 Pro Max 08 preview chip cut to "Teach me t…"
P2
- #4 wordmark tilde floats above the ı; #8 wave fill starts as a hump; #13 04 tip wraps; #24 07 title ~12 pt low; #27 08 SF symbols (accepted); #35 10 no caret; #37 13 date format; #38 13 snow dots; #43 14 header low; #44 deck tile pictures small/bars pale; #49 answer glow gutter; #50 Tilde shadow touches label; #62 deck strength bars pale; #65 legend solid vs dashed; #69 grey "Off" chip
- N4 graded sheet covers long answer; N5 coral tile edge peeks under ¡Bien!; N6 SE 13 nudge row cut by CTA; N7 debug-looking "saved: el café" line on Home after Learn; N8 SE failed panel mostly empty; N9 streak "é" on Tilde's tuft; N10 06 wave tail/stray dot near 75%; N11 09 badges plain grey (design: ice pill); N12 Home section order + bar cuts streak row; N13 test gap: screen 08 step 1 not captured on SE/standard.
Gaps: no night screenshot of 16 streak (judged from older v5 build).

## Verify pass 2 (demo/night/verify/, current code af1aade) — 13 fixed, 12 open, 6 can't tell
Still open: P0 #45/N3 on SE (Check cuts tray, Stuck? hint gone); #10 "do you / know?" wrap; #13 SE tip wrap; #24 07 title ~6 pt low; #37 date format; #38 lock-card snow; N4 SE sheet hides 2nd answer row; N11 SE badges icon-only; N12 SE Home missing streak card.
New: (1) ja Pro Max tray tiles break mid-word ("coffe/e"); (2) streak after quiz shows 0-day/0 words/+0 XP, Progress 0 XP after +5 — DATA BUG; (3) correct zh answer graded wrong ("公园 needs an article"); (4) SE 07 bubble gone, nudge row clipped, 3-line title; (5) SE 08 CTA cuts preview mid-chip; (6) "Today's quiz · Normal" debug-looking label; (7) Progress dots on zero-XP days; (8) blue blob clips profile avatar; (9) iOS slide-to-type tip in SE 10 shot (capture issue).
