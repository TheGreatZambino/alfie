#if targetEnvironment(macCatalyst)
import Foundation
import Combine

// The Mac app has no HealthKit (no entitlement, no framework use). This keeps the same API as
// the iOS manager, reporting "Health unavailable" and returning no data, so shared views
// need no changes.

/// Stand-in for HKWorkoutActivityType; never populated on the Mac.
struct CardioActivityType: Equatable {
    var displayName: String { "Workout" }
    var symbolName: String { "figure.mixed.cardio" }
}

struct CardioWorkout: Identifiable, Equatable {
    let id: UUID
    let activityType: CardioActivityType
    let startDate: Date
    let duration: TimeInterval
    let distanceMiles: Double?
    let activeCalories: Double?
    let sourceName: String

    var statsSummary: String? { nil }
}

@MainActor
final class HealthKitManager: ObservableObject {
    static let shared = HealthKitManager()

    @Published private(set) var isAuthorized = false
    @Published private(set) var recentWorkouts: [CardioWorkout] = []
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var dataVersion = 0

    private init() {}

    var hasRequestedAuthorization: Bool { true }
    var isHealthDataAvailable: Bool { false }
    var canReadWeight: Bool { false }
    var hasRequestedWeightAuthorization: Bool { true }

    func requestAuthorizationAndFetch() async {}
    func notifyForegrounded() {}
    func fetchRecentWorkouts(limit: Int = 20) async {}
    func fetchWorkouts(in interval: DateInterval) async -> [CardioWorkout] { [] }
    func fetchStepCount(in interval: DateInterval) async -> Int { 0 }
    func fetchSleepHours(in interval: DateInterval) async -> [Date: Double] { [:] }
    func fetchHRV(in interval: DateInterval) async -> [Date: Double] { [:] }
    func fetchRestingHeartRate(in interval: DateInterval) async -> [Date: Double] { [:] }
    func requestWeightAuthorization() async {}
    func fetchWeightReadings(since start: Date) async -> [WeightReading] { [] }
    func saveWeight(pounds: Double, date: Date) async -> Bool { false }
    func deleteOwnWeights(on day: Date) async {}
}
#endif
