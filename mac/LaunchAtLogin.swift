import AppKit
import ServiceManagement
import SwiftUI

@MainActor
protocol LoginItemService {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
    func openSettings()
}

@MainActor
struct SystemLoginItemService: LoginItemService {
    var status: SMAppService.Status { SMAppService.mainApp.status }
    func register() throws { try SMAppService.mainApp.register() }
    func unregister() throws { try SMAppService.mainApp.unregister() }
    func openSettings() { SMAppService.openSystemSettingsLoginItems() }
}

@MainActor
final class LaunchAtLoginModel: ObservableObject {
    @Published private(set) var status: SMAppService.Status
    @Published private(set) var error: String?
    private let service: any LoginItemService
    private var retryValue: Bool?

    convenience init() { self.init(service: SystemLoginItemService()) }

    init(service: any LoginItemService) {
        self.service = service
        status = service.status
    }

    var requested: Bool { status == .enabled || status == .requiresApproval }
    func refresh() { status = service.status }

    func setEnabled(_ enabled: Bool) {
        error = nil
        retryValue = nil
        refresh()
        guard enabled != requested else { return }
        do {
            if enabled { try service.register() } else { try service.unregister() }
        } catch {
            self.error = error.localizedDescription
            retryValue = enabled
        }
        refresh()
    }

    func retry() {
        guard let value = retryValue else { return }
        setEnabled(value)
    }

    func openSettings() { service.openSettings() }
}

struct LaunchAtLoginControl: View {
    @StateObject private var model = LaunchAtLoginModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Launch at login", isOn: Binding(get: { model.requested }, set: model.setEnabled))
            if model.status == .requiresApproval {
                Text("Allow Scrollable in Login Items to finish enabling this setting.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Open Login Items Settings") { model.openSettings() }
            } else if model.status == .notFound {
                Text("Login item status is unavailable for this app.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let error = model.error {
                Text("Could not change launch at login: \(error)")
                    .font(.caption).foregroundStyle(.red)
                Button("Retry") { model.retry() }
            }
        }
        .onAppear { model.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refresh()
        }
    }
}
