import Foundation
import UserNotifications

// Only manage notifications created by Pins for individual local tasks.
struct LocalReminder: Equatable {
    let id: String
    let date: Date
    let title: String

    static func upcoming(_ entries: [Entry], now: Date = .now) -> [LocalReminder] {
        entries.compactMap { item in
            guard let date = item.reminderDate, date > now else { return nil }
            return LocalReminder(id: "pins.task." + item.id.uuidString, date: date, title: item.title)
        }.sorted { $0.date < $1.date }
    }
}

final class LocalReminders: NSObject, UNUserNotificationCenterDelegate {
    static let shared = LocalReminders()

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func synchronize(_ scheduled: [LocalReminder]) async throws {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
        let pending = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix("pins.task.") }
        try Task.checkCancellation()
        let upcoming = scheduled.prefix(60)
        let ids = Set(upcoming.map(\.id))
        let old = pending.map(\.identifier).filter { !ids.contains($0) }
        if !old.isEmpty { center.removePendingNotificationRequests(withIdentifiers: old) }
        for task in upcoming {
            try Task.checkCancellation()
            let components = Day.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: task.date)
            if let existing = pending.first(where: { $0.identifier == task.id }),
               existing.content.title == task.title,
               let trigger = existing.trigger as? UNCalendarNotificationTrigger,
               trigger.dateComponents == components { continue }
            let content = UNMutableNotificationContent()
            content.title = task.title
            content.body = "Напоминание о задаче"
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            try await center.add(UNNotificationRequest(identifier: task.id, content: content, trigger: trigger))
        }
    }
}
