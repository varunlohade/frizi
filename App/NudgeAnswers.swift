import Foundation
import UserNotifications

/// Answers to the quiz buttons on Frizi's notifications. The app handles them in the background (no app open).
/// A right answer is a small review of the word; a wrong one makes it a recent mistake, due again tomorrow.
/// Neither counts as today's practice, so the ladder stays as it is.
final class NudgeAnswers: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NudgeAnswers()

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        await Self.handle(action: response.actionIdentifier, info: response.notification.request.content.userInfo)
    }

    /// With the app open, the reply line still shows as a banner.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    /// Records the answer and posts Frizi's reply. Returns the reply, or nil for a tap that is not an answer.
    @discardableResult
    static func handle(action: String, info: [AnyHashable: Any]) async -> String? {
        guard action.hasPrefix("fz.right") || action.hasPrefix("fz.wrong."),
              let word = info["word"] as? String, let answer = info["answer"] as? String else { return nil }
        let lang = info["lang"] as? String ?? "es"
        let choices = info["choices"] as? [String] ?? []
        let right = action == "fz.right"
        let given = right ? answer : Int(action.dropFirst("fz.wrong.".count)).flatMap { choices.indices.contains($0) ? choices[$0] : nil }
        // The same stores a quiz answer writes: the event log, the deck strength and the word's mastery.
        ProgressStore.append(ProgressEvent(kind: .answer, date: Date(), word: word, correct: right, xp: right ? XPRule.rightAnswer : 0, answer: given))
        DeckStore.update(word) { w in w.strength = max(1, min(4, w.strength + (right ? 1 : -1))) }
        let saved = DeckStore.load().first { $0.es == word && ($0.lang ?? "es") == lang }
        MasteryStore.record(word, lang, .recognize, correct: right, gloss: saved?.en, reading: saved?.reading)
        let reply = right ? "\(Language(code: lang).praise) \(word) = \(answer)" : "Not quite. \(word) = \(answer). I'll ask again tomorrow."
        await NudgeScheduler.center.post(reply)
        return reply
    }
}
