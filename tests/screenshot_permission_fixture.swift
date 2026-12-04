import Foundation

@main
enum ScreenshotPermissionFixture {
    @MainActor static func main() {
        var granted = false
        var active = true
        var launches = 0
        var cancellations = 0
        func request() -> ScreenshotPermission {
            ScreenshotPermission(permitted: { granted }, isActive: { active },
                                 onCancel: { cancellations += 1 }, onReady: { launches += 1 })
        }
        let first = request()
        first.check()
        first.check()
        precondition(launches == 0 && cancellations == 0)
        granted = true
        first.check()
        first.check()
        first.cancel()
        precondition(launches == 1 && cancellations == 0)

        granted = false
        let closed = request()
        closed.cancel()
        granted = true
        closed.check()
        precondition(launches == 1 && cancellations == 1)

        let invalidated = request()
        active = false
        invalidated.check()
        active = true
        invalidated.check()
        precondition(launches == 1 && cancellations == 2)
        print("Screenshot permission recovery resumes once and respects cancellation and closed reviews.")
    }
}
