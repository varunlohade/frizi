import Foundation
import NaturalLanguage
func tokens(_ s: String, _ lang: NLLanguage) -> [String] {
  let t = NLTokenizer(unit: .word); t.setLanguage(lang); t.string = s
  return t.tokens(for: s.startIndex..<s.endIndex).map { String(s[$0]) }
}
func latin(_ s: String) -> String {
  let m = NSMutableString(string: s); CFStringTransform(m, nil, kCFStringTransformToLatin, false); return m as String
}
func jaReading(_ s: String) -> [(String,String)] {
  var out: [(String,String)] = []
  let tok = CFStringTokenizerCreate(nil, s as CFString, CFRangeMake(0, (s as NSString).length), kCFStringTokenizerUnitWord, Locale(identifier: "ja") as CFLocale)
  while CFStringTokenizerAdvanceToNextToken(tok) != [] {
    let r = CFStringTokenizerGetCurrentTokenRange(tok)
    let w = (s as NSString).substring(with: NSRange(location: r.location, length: r.length))
    let lat = CFStringTokenizerCopyCurrentTokenAttribute(tok, kCFStringTokenizerAttributeLatinTranscription) as? String ?? ""
    let kana = NSMutableString(string: lat); CFStringTransform(kana, nil, kCFStringTransformLatinHiragana, false)
    out.append((w, "\(kana) / \(lat)"))
  }
  return out
}
let zh = "我明天会在那里。", ja = "明日そこに行きます。", ko = "내일 거기에 있을게요.", es = "Estaré allí mañana."
print("zh", tokens(zh,.simplifiedChinese), latin(zh))
print("ja", tokens(ja,.japanese)); for (w,r) in jaReading(ja) { print("  ", w, r) }
print("ko", tokens(ko,.korean), latin(ko))
print("es", tokens(es,.spanish))
