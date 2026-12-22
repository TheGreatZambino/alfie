#if targetEnvironment(macCatalyst)
import Foundation

/// Live Activities don't exist on the Mac; keep the call sites unchanged.
@MainActor
final class WorkoutLiveActivityManager {
    static let shared = WorkoutLiveActivityManager()
    func start(name: String, startDate: Date, state: WorkoutActivityAttributes.ContentState) {}
    func update(_ state: WorkoutActivityAttributes.ContentState) {}
    func end() {}
}
#else
import ActivityKit
import Foundation

@MainActor
final class WorkoutLiveActivityManager {
    static let shared = WorkoutLiveActivityManager()

    private var activity: Activity<WorkoutActivityAttributes>?

    func start(name: String, startDate: Date, state: WorkoutActivityAttributes.ContentState) {
        guard activity == nil, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        // Clear anything left over from a previous run (e.g. the app was killed mid-workout).
        for stale in Activity<WorkoutActivityAttributes>.activities {
            Task { await stale.end(nil, dismissalPolicy: .immediate) }
        }
        let attributes = WorkoutActivityAttributes(workoutName: name, startDate: startDate)
        activity = try? Activity.request(attributes: attributes, content: .init(state: state, staleDate: nil))
    }

    func update(_ state: WorkoutActivityAttributes.ContentState) {
        guard let activity else { return }
        Task { await activity.update(.init(state: state, staleDate: nil)) }
    }

    func end() {
        guard let activity else { return }
        self.activity = nil
        Task { await activity.end(nil, dismissalPolicy: .immediate) }
    }
}
#endif
