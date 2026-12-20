import Foundation
import UserNotifications

@MainActor
final class NotificationManager: ObservableObject {
    static let shared = NotificationManager()

    @Published var authorizationStatus: UNAuthorizationStatus = .notDetermined

    private init() {
        Task { await refreshStatus() }
    }

    func refreshStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        authorizationStatus = settings.authorizationStatus
    }

    func requestPermission() async -> Bool {
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
            await refreshStatus()
            return granted
        } catch {
            return false
        }
    }

    func syncReminders(
        for subscriptions: [SubscriptionItem],
        enabled: Bool,
        lang: AppLanguage,
        currency: CurrencyCode
    ) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard enabled else { return }

        let cal = Calendar.current
        for item in subscriptions where item.status != .canceled && item.reminderDaysBefore > 0 {
            guard let triggerDate = cal.date(byAdding: .day, value: -item.reminderDaysBefore, to: item.nextBillingDate) else {
                continue
            }
            var comps = cal.dateComponents([.year, .month, .day], from: triggerDate)
            comps.hour = 9
            comps.minute = 0

            guard let fireDate = cal.date(from: comps), fireDate > Date() else { continue }

            let content = UNMutableNotificationContent()
            let priceText = L10n.money(item.amount, currency: currency)
            content.title = L10n.t(
                "Upcoming Renewal: \(item.name)",
                "续费提醒：\(item.name)",
                lang
            )
            content.body = L10n.t(
                "\(priceText) will renew in \(item.reminderDaysBefore) day(s). Open PocketPulse to review or cancel.",
                "将在 \(item.reminderDaysBefore) 天后扣费 \(priceText)，打开口袋脉搏检查或取消订阅。",
                lang
            )
            content.sound = .default

            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let request = UNNotificationRequest(
                identifier: "pocketpulse.sub.\(item.id.uuidString)",
                content: content,
                trigger: trigger
            )
            center.add(request)
        }
    }
}
