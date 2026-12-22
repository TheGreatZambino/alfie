import Foundation
import WidgetKit

/// Publishes the book goals to the App Group so the home screen widget can show them.
enum BooksWidgetSync {
    @MainActor
    static func update(books: [Book], now: Date = Date(), calendar: Calendar = .current) {
        let defaults = UserDefaults.standard
        let counts = BookStats.finishedCounts(books.flatMap(\.readRecords), now: now, calendar: calendar)
        let snapshot = BooksSnapshot(
            monthBooks: counts.month,
            monthlyGoal: defaults.integer(forKey: BookGoalKeys.monthly),
            yearBooks: counts.year,
            yearlyGoal: defaults.integer(forKey: BookGoalKeys.yearly),
            currentTitle: books.first { $0.status == .reading }?.title,
            updatedAt: now
        )
        WidgetSnapshotStore.update { $0.books = snapshot }
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetSnapshotStore.homeWidgetKind)
    }
}
