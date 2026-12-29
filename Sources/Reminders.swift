import Foundation
import UserNotifications

/// Daily reminders as Mac notifications, up to four times a day. The next seven days are planned whenever the
/// progress changes; a day whose goal is met gets no more reminders.
enum Reminders {
    private static var lastPlan = ""
    private static let prefix = "keelson-reminder-"

    static func refresh(_ progress: Progress) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let now = Date()
        let today = Day(date: now)
        let metToday = progress.goalMet(today.epochDay)
        let plan = "\(progress.remind)|\(progress.remindAt)|\(today.iso)|\(metToday)|\(Calendar.current.component(.hour, from: now))"
        guard plan != lastPlan else { return }
        lastPlan = plan
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            center.removePendingNotificationRequests(withIdentifiers: pending.map { $0.identifier }.filter { $0.hasPrefix(prefix) })
            guard progress.remind else { return }
            center.requestAuthorization(options: [.alert, .sound]) { allowed, _ in
                guard allowed else { return }
                schedule(center, progress, today, metToday, now)
            }
        }
    }

    private static func schedule(_ center: UNUserNotificationCenter, _ progress: Progress, _ today: Day, _ metToday: Bool, _ now: Date) {
        for offset in 0..<7 {
            if offset == 0 && metToday {
                continue
            }
            let day = today.plus(offset)
            for minutes in progress.remindAt {
                var parts = DateComponents(year: day.year, month: day.month, day: day.day, hour: minutes / 60, minute: minutes % 60)
                parts.second = 0
                guard let when = Calendar.current.date(from: parts), when > now else { continue }
                let content = UNMutableNotificationContent()
                content.title = "Keelson"
                content.body = "Time for today's questions. A short set keeps the streak going."
                let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
                center.add(UNNotificationRequest(identifier: prefix + day.iso + "-\(minutes)", content: content, trigger: trigger))
            }
        }
    }
}
