import AppKit
import SwiftUI
import UserNotifications

struct ReminderDecision: Decodable {
    let id: String
    let title: String
    let due_at: Int
    var due: Date { Date(timeIntervalSince1970: Double(due_at)) }
}

@MainActor
final class LaterNotifications: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = LaterNotifications()
    static let preference = "laterNotificationsEnabled"
    private let prefix = "scrollable.later."
    private var revision = 0
    private var authorizationRevision = 0
    private var task: Task<Void, Never>?
    private weak var model: LibraryModel?
    @Published var status = ""
    var openLibrary: (() -> Void)?

    func attach(model: LibraryModel, openLibrary: @escaping () -> Void) {
        self.model = model
        self.openLibrary = openLibrary
        UNUserNotificationCenter.current().delegate = self
        reconcile()
    }

    func setEnabled(_ enabled: Bool) {
        authorizationRevision += 1
        let choice = authorizationRevision
        if !enabled {
            UserDefaults.standard.set(false, forKey: Self.preference)
            status = "Notifications are off."
            reconcile()
            return
        }
        Task {
            do {
                let allowed = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
                guard choice == authorizationRevision else { return }
                UserDefaults.standard.set(allowed, forKey: Self.preference)
                status = allowed ? "Notifications are on." : "Notifications are denied. Allow them in System Settings."
                reconcile()
            } catch {
                guard choice == authorizationRevision else { return }
                UserDefaults.standard.set(false, forKey: Self.preference)
                status = "Could not enable notifications: \(error.localizedDescription)"
            }
        }
    }

    func reconcile() {
        revision += 1
        let current = revision
        task?.cancel()
        guard let model else { return }
        let vault = model.vault
        let enabled = UserDefaults.standard.bool(forKey: Self.preference)
        task = Task {
            let center = UNUserNotificationCenter.current()
            if !enabled {
                let existing = await center.pendingNotificationRequests()
                guard current == revision else { return }
                center.removePendingNotificationRequests(withIdentifiers: existing.map(\.identifier).filter { $0.hasPrefix(prefix) })
                return
            }
            let settings = await center.notificationSettings()
            guard current == revision else { return }
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
                status = "Notifications are denied. Allow them in System Settings."
                return
            }
            do {
                let data = try await VaultRPC.call("pending_reminders", [:], vault: vault)
                let items = try JSONDecoder().decode([ReminderDecision].self, from: data)
                guard current == revision, model.vault == vault, !Task.isCancelled else { return }
                let reminders = Array(items.prefix(64))
                let existing = await center.pendingNotificationRequests()
                guard current == revision, model.vault == vault else { return }
                center.removePendingNotificationRequests(withIdentifiers: existing.map(\.identifier).filter { $0.hasPrefix(prefix) })
                for reminder in reminders {
                    guard current == revision, model.vault == vault, !Task.isCancelled else { return }
                    let content = UNMutableNotificationContent()
                    content.title = "Back in your inbox"
                    content.body = reminder.title
                    content.sound = .default
                    content.userInfo = ["capture": reminder.id, "vault": vault.path]
                    let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, reminder.due.timeIntervalSinceNow), repeats: false)
                    try await center.add(UNNotificationRequest(identifier: prefix + reminder.id, content: content, trigger: trigger))
                }
                status = items.count > reminders.count ? "Scheduled \(reminders.count) reminders; later reminders will be scheduled as slots become available." : "Notifications are on."
            } catch {
                if current == revision { status = "Could not schedule reminders: \(error.localizedDescription)" }
            }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        let id = response.notification.request.content.userInfo["capture"] as? String
        let vault = response.notification.request.content.userInfo["vault"] as? String
        Task { @MainActor in
            defer { completionHandler() }
            guard let model = self.model, let id, let vault else { return }
            do {
                if model.vault.path != vault { try model.switchVault(URL(fileURLWithPath: vault, isDirectory: true)) }
                model.incomingID = id
                self.openLibrary?()
            } catch {
                model.error = error.localizedDescription
            }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}

struct LaterNotificationSettings: View {
    @ObservedObject private var notifications = LaterNotifications.shared
    @AppStorage(LaterNotifications.preference) private var enabled = false
    var body: some View {
        Section("Later") {
            Toggle("Reminder notifications", isOn: Binding(get: { enabled }, set: { notifications.setEnabled($0) }))
            if !notifications.status.isEmpty { Text(notifications.status).foregroundStyle(.secondary) }
        }
    }
}
