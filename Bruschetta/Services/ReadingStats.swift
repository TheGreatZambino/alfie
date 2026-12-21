import Foundation

/// Pure helpers for reading streaks and the daily goal. Kept free of SwiftData so they are easy to test.
enum ReadingStats {
    /// The distinct calendar days that have at least one logged session.
    static func readingDays(_ dates: [Date], calendar: Calendar = .current) -> Set<Date> {
        Set(dates.map { calendar.startOfDay(for: $0) })
    }

    /// Consecutive days read, ending today. If nothing is logged yet today the streak is still
    /// alive as long as yesterday was read — it only breaks once a whole day has been missed.
    static func currentStreak(days: Set<Date>, today: Date = Date(), calendar: Calendar = .current) -> Int {
        var cursor = calendar.startOfDay(for: today)
        if !days.contains(cursor) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: cursor), days.contains(yesterday) else { return 0 }
            cursor = yesterday
        }
        var streak = 0
        while days.contains(cursor) {
            streak += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return streak
    }

    static func longestStreak(days: Set<Date>, calendar: Calendar = .current) -> Int {
        var longest = 0
        for day in days {
            // Only count from the start of a run.
            if let previous = calendar.date(byAdding: .day, value: -1, to: day), days.contains(previous) { continue }
            var length = 0
            var cursor = day
            while days.contains(cursor) {
                length += 1
                guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
                cursor = next
            }
            longest = max(longest, length)
        }
        return longest
    }

    /// Fraction of the daily goal reached (0...1). A goal of 0 means no goal is set.
    static func goalProgress(minutesToday: Int, goalMinutes: Int) -> Double {
        guard goalMinutes > 0 else { return 0 }
        return min(1, Double(minutesToday) / Double(goalMinutes))
    }
}
