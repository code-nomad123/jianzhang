import Foundation
import UserNotifications

extension Notification.Name {
    static let recurringRuleTapped = Notification.Name("JianZhang.recurringRuleTapped")
}

struct RecurringSchedule {
    let identifier: String
    let title: String
    let body: String
    let ruleUID: String
    let dateComponents: DateComponents
}

/// 固定支出/收入的本地通知提醒（iOS 本地通知，不需要服务器）
final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()
    private override init() { super.init() }

    func configure() {
        UNUserNotificationCenter.current().delegate = self
    }

    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    /// 在通知中心点击某条固定支出提醒
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if let uid = response.notification.request.content.userInfo["ruleUID"] as? String {
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .recurringRuleTapped, object: uid)
            }
        }
        completionHandler()
    }

    /// 允许应用在前台时也显示通知横幅
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    /// 重排所有固定支出提醒（在视图主线程调用）
    func reschedule(rules: [RecurringRule]) {
        var schedules: [RecurringSchedule] = []
        for rule in rules where rule.isEnabled {
            let next = nextRecurringDate(start: rule.startDate, frequency: rule.frequency)
            if let end = rule.endDate, next > Calendar.current.startOfDay(for: end) {
                continue
            }
            var comps = Calendar.current.dateComponents([.year, .month, .day], from: next)
            comps.hour = 9
            comps.minute = 0
            let title = rule.type == .expense ? "固定支出提醒" : "固定收入提醒"
            let body = "\(rule.name) \(cleanAmountText(rule.amount)) 元（\(rule.frequency.rawValue)一次），记得记一笔"
            schedules.append(
                RecurringSchedule(
                    identifier: "recurring-\(rule.uid.uuidString)",
                    title: title,
                    body: body,
                    ruleUID: rule.uid.uuidString,
                    dateComponents: comps
                )
            )
        }

        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            let oldIDs = pending.map(\.identifier).filter { $0.hasPrefix("recurring-") }
            center.removePendingNotificationRequests(withIdentifiers: oldIDs)
            for item in schedules {
                let content = UNMutableNotificationContent()
                content.title = item.title
                content.body = item.body
                content.sound = .default
                content.userInfo = ["ruleUID": item.ruleUID]
                let trigger = UNCalendarNotificationTrigger(dateMatching: item.dateComponents, repeats: false)
                let request = UNNotificationRequest(identifier: item.identifier, content: content, trigger: trigger)
                center.add(request)
            }
        }
    }
}
