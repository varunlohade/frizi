# Tilde the yeti, round 4 (close to the Yazio yeti)

## Files
- `sheet.png` (2400x1600): A cobalt, B violet, C tangerine; idle with the ñ card, think with a phone, cheer with the ¡sí! bubble, sulk.
- `hero.png` (1200x1200): A cobalt cheering, the app icon, chips at 48, 32 and 24 px, and the 24 px glyph zoomed.
- `compare.png`: yazio-1 next to Tilde idle and Tilde cheer at the same fur height.
- `yeti.py`: the parametric rig. `character(variant, mood, uid)` returns SVG in a 600x600 box.
- Rebuild: `python3 build.py sheet hero compare` (needs `rsvg-convert`). SVG sources land in `r4/`.
- Round 3 files are now `yeti-r3.py`, `build-r3.py` and `*-r3.*`.

## What matches Yazio
Flat vector, pear body with the head inside it, a two-hue radial glow (light core under the face, darker rim),
hanging pointed fur tufts on the outline, a few short fur strokes, short thick legs with outward feet,
chunky capsule arms with small claw tufts, a big white mask with a scalloped fringe, two black oval eyes,
an open D-shaped grin with a row of round top teeth and a pink tongue, and a soft grey floor shadow.

## What differs (on purpose)
1. Colour: cobalt, violet or tangerine. No teal or green.
2. Top: a fat ñ-tilde fur curl and two small round ears. No horns, no pointy black-lined ears.
3. Mask: three scallops, a slightly rounder and wider mask.
4. Props: the ñ flashcard, a phone, the ¡sí! speech bubble.

## Colours
| | Rim | Glow core | Hem, tilde tip, claws | Arms, legs | Props, icon ground |
|---|---|---|---|---|---|
| A Cobalt | #2B57EE | #4ED8FF | #ABA4FF | #2F5FF2 | #1C2F9C |
| B Violet | #7438EC | #E07CFF | #FF8FD6 | #7A40F0 | #3F1D96 |
| C Tangerine | #FF6414 | #FFC93A | #FFE36A | #FF6C1E | #B23C06 |

Shared: mask #FFFFFF, eyes and mouth #141218, teeth #F1F1F4, tongue #FF86CF,
bubble #E5E8EE, floor shadow #E9EBF1. Fur strokes: rim mixed 18% toward black at 30% opacity.
Type: Arial Rounded MT Bold.

## Pick
A cobalt. It reads furthest from Yazio's teal, the cyan core gives the same glow as Yazio,
and white type sits well on its deep #1C2F9C icon ground.
