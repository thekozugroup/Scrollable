import Foundation
import ServiceManagement

@MainActor
private final class FakeService: LoginItemService {
    var status: SMAppService.Status = .notRegistered
    var fail = false
    var registrations = 0
    var unregistrations = 0
    var settingsOpened = 0
    func register() throws {
        registrations += 1
        if fail { throw Failure.simulated }
        status = .requiresApproval
    }
    func unregister() throws {
        unregistrations += 1
        if fail { throw Failure.simulated }
        status = .notRegistered
    }
    func openSettings() { settingsOpened += 1 }
    enum Failure: Error { case simulated }
}

@main
struct LaunchAtLoginFixture {
    @MainActor static func main() {
        let service = FakeService()
        let model = LaunchAtLoginModel(service: service)
        precondition(!model.requested && service.registrations == 0)
        service.fail = true
        model.setEnabled(true)
        precondition(!model.requested && model.error != nil && service.registrations == 1)
        service.fail = false
        model.retry()
        precondition(model.requested && model.status == .requiresApproval && model.error == nil)
        model.openSettings()
        precondition(service.settingsOpened == 1)
        service.status = .enabled
        model.refresh()
        precondition(model.requested && model.status == .enabled)
        service.fail = true
        model.setEnabled(false)
        precondition(model.requested && model.error != nil)
        service.fail = false
        model.retry()
        precondition(!model.requested && model.status == .notRegistered && model.error == nil)
        model.setEnabled(false)
        precondition(service.unregistrations == 2)
        service.status = .requiresApproval
        model.refresh()
        model.setEnabled(false)
        precondition(model.status == .notRegistered && service.unregistrations == 3)
        model.setEnabled(true)
        service.status = .enabled
        model.setEnabled(false)
        precondition(service.status == .notRegistered && service.unregistrations == 4)
        service.status = .notFound
        model.refresh()
        precondition(!model.requested && model.status == .notFound)
        print("Launch at login fixture passed")
    }
}
