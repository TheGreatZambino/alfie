import Foundation

/// The optional pillars of the app a user can choose to track. Overview is always shown;
/// these gate the Finances/Workouts/Nutrition tabs and their related setup steps.
enum TrackedModule: String, CaseIterable, Identifiable, Hashable {
    case finance
    case workouts
    case nutrition
    case retirement
    case books
    case restaurants

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .finance: return "Finances"
        case .workouts: return "Workouts"
        case .nutrition: return "Nutrition"
        case .retirement: return "Retirement"
        case .books: return "Books"
        case .restaurants: return "Restaurants"
        }
    }

    var icon: String {
        switch self {
        case .finance: return "wallet.bifold.fill"
        case .workouts: return "figure.strengthtraining.traditional"
        case .nutrition: return "fork.knife"
        case .retirement: return "chart.line.uptrend.xyaxis"
        case .books: return "books.vertical"
        case .restaurants: return "mappin.and.ellipse"
        }
    }

    /// The daily reminder notification(s) for this module. Finance and Workouts fire once a day;
    /// Nutrition fires three times to nudge water intake throughout the day.
    var reminderSlots: [ReminderSlot] {
        switch self {
        case .finance:
            return [
                ReminderSlot(
                    secondsFromMidnight: 18 * 3600,
                    title: "Log today's spending",
                    body: "Keep your budget up to date — add any purchases from today."
                )
            ]
        case .workouts:
            return [
                ReminderSlot(
                    secondsFromMidnight: 6 * 3600,
                    title: "Rise and shine",
                    body: "Let's start the day with a workout!"
                )
            ]
        case .nutrition:
            return [
                ReminderSlot(secondsFromMidnight: 10 * 3600, title: "Stay hydrated", body: "Log your water intake and remember to hydrate today."),
                ReminderSlot(secondsFromMidnight: 14 * 3600, title: "Stay hydrated", body: "How's your water intake looking? Log it and keep hydrating."),
                ReminderSlot(secondsFromMidnight: 18 * 3600, title: "Stay hydrated", body: "Log today's water intake — and don't forget to drink more water.")
            ]
        case .retirement:
            return [
                ReminderSlot(
                    secondsFromMidnight: 9 * 3600,
                    title: "Update your retirement balances",
                    body: "Take a minute to refresh your account balances so your projections stay accurate.",
                    dayOfMonth: 1
                )
            ]
        case .books:
            return [
                ReminderSlot(
                    secondsFromMidnight: 20 * 3600,
                    title: "Time to read",
                    body: "Spend a few minutes with your book tonight."
                )
            ]
        case .restaurants:
            return [
                ReminderSlot(
                    secondsFromMidnight: 17 * 3600,
                    title: "Where to eat tonight?",
                    body: "Check your saved restaurants and get directions."
                )
            ]
        }
    }

    static let storageKey = "trackedModules"

    /// Modules tracked by default. Retirement is opt-in so users who don't want it are never
    /// asked for the extra income details it needs.
    static let defaultModules: Set<TrackedModule> = [.finance, .workouts, .nutrition]

    /// The default modules, joined for the default @AppStorage value.
    static let defaultRawValue = allCases.filter(defaultModules.contains).map(\.rawValue).joined(separator: ",")

    static func set(fromRawValue rawValue: String) -> Set<TrackedModule> {
        let modules = rawValue
            .split(separator: ",")
            .compactMap { TrackedModule(rawValue: String($0)) }
        return modules.isEmpty ? defaultModules : Set(modules)
    }

    static func rawValue(from modules: Set<TrackedModule>) -> String {
        allCases.filter(modules.contains).map(\.rawValue).joined(separator: ",")
    }
}
