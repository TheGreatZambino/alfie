import Foundation
import WidgetKit

/// Publishes today's reading to the App Group so the home screen widget can show it.
enum BooksWidgetSync {
    @MainActor
    static func update(books: [Book], sessions: [ReadingSession], now: Date = Date(), calendar: Calendar = .current) {
        let defaults = UserDefaults.standard
        let days = ReadingStats.readingDays(sessions.map(\.date), calendar: calendar)
        let monthBooks = books.filter { book in
            book.finishedReads.contains { read in
                guard let finish = read.finishDate else { return false }
                return calendar.isDate(finish, equalTo: now, toGranularity: .month)
            }
        }.count
        let snapshot = BooksSnapshot(
            streak: ReadingStats.currentStreak(days: days, today: now, calendar: calendar),
            minutesToday: sessions.filter { calendar.isDate($0.date, inSameDayAs: now) }.reduce(0) { $0 + $1.minutes },
            dailyGoalMinutes: defaults.integer(forKey: BookGoalKeys.dailyMinutes),
            monthBooks: monthBooks,
            monthlyGoal: defaults.integer(forKey: BookGoalKeys.monthly),
            currentTitle: books.first { $0.status == .reading }?.title,
            lastReadDay: days.max(),
            updatedAt: now
        )
        WidgetSnapshotStore.update { $0.books = snapshot }
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetSnapshotStore.homeWidgetKind)
    }
}
