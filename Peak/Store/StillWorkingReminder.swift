import Foundation
import SwiftData
import UserNotifications

/// «Stai ancora allenandoti?» (regola in `StillWorking`): una notifica a un allenamento rimasto aperto, e la stessa domanda all'apertura dell'app.
/// Non chiede mai il permesso (lo chiede il recupero, in primo piano): senza, resta solo la domanda all'apertura.
enum StillWorkingReminder {

    private static let notificationID = "still-working"
    private static let snoozeKey = "stillWorking.snoozedUntil"

    /// L'allenamento in corso (uno solo), se non è in pausa.
    static func running(_ context: ModelContext) -> Workout? {
        let open = (try? context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.endedAt == nil }))) ?? []
        guard let w = open.max(by: { $0.date < $1.date }), !w.isPaused else { return nil }
        return w
    }

    private static func lastActivity(_ w: Workout) -> Date { w.setList.map(\.createdAt).max().map { max($0, w.date) } ?? w.date }

    /// Il rinvio vale per l'allenamento a cui è stato dato.
    private static func snoozedUntil(_ w: Workout) -> Date? {
        guard let s = UserDefaults.standard.string(forKey: snoozeKey), let sep = s.firstIndex(of: "|"), String(s[..<sep]) == w.uuid.uuidString,
              let t = Double(s[s.index(after: sep)...]) else { return nil }
        return Date(timeIntervalSince1970: t)
    }

    static func isDue(_ w: Workout, now: Date = .now) -> Bool {
        StillWorking.isDue(now: now, lastActivity: lastActivity(w), snoozedUntil: snoozedUntil(w))
    }

    /// «Sì, continuo»: la domanda torna fra altre 3 ore.
    static func snooze(_ w: Workout, now: Date = .now) {
        UserDefaults.standard.set("\(w.uuid.uuidString)|\(now.addingTimeInterval(StillWorking.interval).timeIntervalSince1970)", forKey: snoozeKey)
    }

    /// L'app va in secondo piano: la notifica arriva alla scadenza (almeno fra un minuto).
    static func schedule(_ w: Workout) {
        let fire = max(StillWorking.at(lastActivity: lastActivity(w), snoozedUntil: snoozedUntil(w)), Date.now.addingTimeInterval(60))
        let seconds = fire.timeIntervalSinceNow
        Task { @MainActor in
            let center = UNUserNotificationCenter.current()
            center.removePendingNotificationRequests(withIdentifiers: [notificationID])
            let status = await center.notificationSettings().authorizationStatus
            guard status == .authorized || status == .provisional else { return }
            let content = UNMutableNotificationContent()
            content.title = "Allenamento in corso".tr
            content.body = "Stai ancora allenandoti?".tr
            content.sound = (UserDefaults.standard.object(forKey: SoundFX.enabledKey) as? Bool ?? true) ? .default : nil
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: notificationID, content: content, trigger: trigger))
        }
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [notificationID])
    }
}
