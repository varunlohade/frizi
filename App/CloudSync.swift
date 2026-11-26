import FirebaseAuth
import FirebaseFirestore
import Foundation

/// Deck sync: `users/{uid}/words/{lang}_{word}` = {word, meaning, lang, reading, strength, savedAt}.
/// Saved words only; never a typed sentence. Pull merges the remote deck into the App Group store
/// (after Google sign-in on a new phone); push writes the local deck.
enum CloudSync {
    private static var uid: String? { FirebaseSetup.isConfigured ? Auth.auth().currentUser?.uid : nil }

    private static func docID(_ w: SavedWord) -> String {
        "\(w.lang ?? "es")_\(w.es)".replacingOccurrences(of: "/", with: "_")
    }

    static func push(_ deck: [SavedWord]) async {
        guard let uid else { return }
        let col = Firestore.firestore().collection("users").document(uid).collection("words")
        let batch = Firestore.firestore().batch()
        for w in deck {
            var data: [String: Any] = ["word": w.es, "meaning": w.en, "lang": w.lang ?? "es", "strength": w.strength,
                                       "savedAt": Timestamp(date: w.savedAt)]
            if let r = w.reading { data["reading"] = r }
            batch.setData(data, forDocument: col.document(docID(w)), merge: true)
        }
        do {
            try await batch.commit()
            print("FRIZI_SYNC=pushed \(deck.count) words uid \(uid)")
        } catch {
            print("FRIZI_SYNC=push failed reason=\(error.localizedDescription)")
        }
    }

    static func pull() async {
        guard let uid else { return }
        do {
            let snap = try await Firestore.firestore().collection("users").document(uid).collection("words").getDocuments()
            for doc in snap.documents {
                let d = doc.data()
                guard let word = d["word"] as? String, let meaning = d["meaning"] as? String else { continue }
                DeckStore.add(SavedWord(es: word, en: meaning, picture: nil, strength: d["strength"] as? Int ?? 1,
                                        savedAt: (d["savedAt"] as? Timestamp)?.dateValue() ?? Date(),
                                        lang: d["lang"] as? String, reading: d["reading"] as? String))
            }
            print("FRIZI_SYNC=pulled \(snap.documents.count) words uid \(uid)")
        } catch {
            print("FRIZI_SYNC=pull failed reason=\(error.localizedDescription)")
        }
    }
}
