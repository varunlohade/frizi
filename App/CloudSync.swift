import FirebaseAuth
import FirebaseFirestore
import Foundation

/// Deck sync: `users/{uid}/words/{lang}_{word}` = {word, meaning, lang, reading, strength, savedAt}.
/// Saved words only; never a typed sentence. Pull merges the remote deck into the App Group store
/// (after Google sign-in on a new phone); push writes the local deck.
enum CloudSync {
    /// The signed-in uid; on launch, waits up to 10 s for the anonymous sign-in to finish.
    private static func userID() async -> String? {
        guard FirebaseSetup.isConfigured else { return nil }
        for _ in 0..<20 {
            if let id = Auth.auth().currentUser?.uid { return id }
            try? await Task.sleep(for: .milliseconds(500))
        }
        print("FRIZI_SYNC=skipped reason=no signed-in user")
        return nil
    }

    private static func docID(_ w: SavedWord) -> String {
        "\(w.lang ?? "es")_\(w.es)".replacingOccurrences(of: "/", with: "_")
    }

    static func push(_ deck: [SavedWord]) async {
        guard let uid = await userID() else { return }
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

    #if DEBUG
    /// Launch argument "-syncProbe": write the deck, then read it back from the server, and log each doc path.
    static func probe(_ deck: [SavedWord]) async {
        await push(deck)
        guard let uid = await userID() else { return }
        do {
            let snap = try await Firestore.firestore().collection("users").document(uid).collection("words").getDocuments(source: .server)
            for d in snap.documents { print("FRIZI_SYNC_READBACK path=\(d.reference.path) word=\(d.data()["word"] ?? "-")") }
            print("FRIZI_SYNC_PROBE=ok read \(snap.documents.count) docs from server")
        } catch {
            print("FRIZI_SYNC_PROBE=failed reason=\(error.localizedDescription)")
        }
    }
    #endif

    static func pull() async {
        guard let uid = await userID() else { return }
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
