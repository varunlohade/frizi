# CJK tiles + readings — verified by steve on this Mac (2026-11-27), no AI needed

Script: docs/cjk-spike.swift (run: `swift docs/cjk-spike.swift`). Results:
- zh "我明天会在那里。" → NLTokenizer(.simplifiedChinese): [我, 明天, 会, 在, 那里]; pinyin via CFStringTransform(kCFStringTransformToLatin): "wǒ míng tiān huì zài nà lǐ"
- ja "明日そこに行きます。" → NLTokenizer(.japanese): [明日, そこ, に, 行き, ます]; reading via CFStringTokenizer + kCFStringTokenizerAttributeLatinTranscription → kana via kCFStringTransformLatinHiragana: 明日 あす/asu, 行き いき/iki …
  NOTE: 明日 came out "asu" (valid but "ashita" is the everyday reading). Let the model (on-device/cloud) confirm/override readings for the taught word; use the tokenizer reading as the instant default.
- ko "내일 거기에 있을게요." → [내일, 거기에, 있을게요]; romanization via ToLatin: "naeil geogie iss-eulgeyo" (OK as a hint; not Revised Romanization exactly).
- es → space split works.
Use: tiles = tokenizer output (drop punctuation), reading line under each tile/word, CJK font fallback is automatic in SwiftUI (check SE width: CJK tiles are narrower, Korean eojeol tiles can be long — allow 2 rows).
