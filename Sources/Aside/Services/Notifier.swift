import AsideCore
import UserNotifications

/// Every notification is set on this iPhone. There is no server.
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    var onOpen: (Plan.ID) -> Void = { _ in }
    private let center = UNUserNotificationCenter.current()

    private nonisolated static let planKey = "plan"

    override init() {
        super.init()
        center.delegate = self
    }

    func askPermission() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func isRefused() async -> Bool {
        await center.notificationSettings().authorizationStatus == .denied
    }

    func replaceUpcoming(_ notices: [Notice]) {
        center.removeAllPendingNotificationRequests()
        for notice in notices {
            guard let at = notice.at else { continue }
            let moment = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: at)
            add(notice, picture: nil, trigger: UNCalendarNotificationTrigger(dateMatching: moment, repeats: false))
        }
    }

    func show(_ notices: [Notice], pictures: (Plan.ID?) -> URL?) {
        for notice in notices { add(notice, picture: pictures(notice.plan), trigger: nil) }
    }

    private func add(_ notice: Notice, picture: URL?, trigger: UNNotificationTrigger?) {
        let content = UNMutableNotificationContent()
        content.title = notice.title
        content.body = notice.body
        content.sound = .default
        if let plan = notice.plan {
            content.userInfo[Self.planKey] = plan.uuidString
            content.threadIdentifier = plan.uuidString
        }
        if let attachment = picture.flatMap(Self.attachment) { content.attachments = [attachment] }
        center.add(UNNotificationRequest(identifier: notice.id, content: content, trigger: trigger))
    }

    /// iOS moves an attached file into its own storage, so it gets a copy.
    private static func attachment(_ picture: URL) -> UNNotificationAttachment? {
        let copy = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).\(picture.pathExtension)")
        do {
            try FileManager.default.copyItem(at: picture, to: copy)
            return try UNNotificationAttachment(identifier: copy.lastPathComponent, url: copy)
        } catch {
            return nil
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let plan = (response.notification.request.content.userInfo[Self.planKey] as? String).flatMap(UUID.init(uuidString:))
        if let plan { Task { @MainActor in self.onOpen(plan) } }
        completionHandler()
    }
}
