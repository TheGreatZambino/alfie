import SwiftUI
import SwiftData

/// The Books card on the Overview: today's reading against the daily goal, plus the streak.
struct BooksOverviewRow: View {
    @Query private var sessions: [ReadingSession]
    @Query private var reads: [BookRead]
    @AppStorage(BookGoalKeys.monthly) private var monthlyGoal = 0
    @AppStorage("bookDailyGoalMinutes") private var dailyGoalMinutes = 0
    let action: () -> Void

    private var minutesToday: Int {
        sessions.filter { Calendar.current.isDateInToday($0.date) }.reduce(0) { $0 + $1.minutes }
    }

    /// Books finished this calendar month.
    private var booksThisMonth: Int {
        reads.filter { read in
            guard read.status == .finished, let finish = read.finishDate else { return false }
            return Calendar.current.isDate(finish, equalTo: Date(), toGranularity: .month)
        }.count
    }

    private var streak: Int {
        ReadingStats.currentStreak(days: ReadingStats.readingDays(sessions.map(\.date)))
    }

    var body: some View {
        PillarRow(
            pillar: .books,
            label: "READING",
            heroValue: monthlyGoal > 0 ? "\(booksThisMonth)" : "\(minutesToday)",
            supporting: supportingText
        ) {
            SegmentedBar(segments: [.init(fraction: barFraction, color: .books)], trackColor: .booksTint)
        } action: {
            action()
        }
    }

    private var barFraction: Double {
        if monthlyGoal > 0 { return min(1, Double(booksThisMonth) / Double(monthlyGoal)) }
        return ReadingStats.goalProgress(minutesToday: minutesToday, goalMinutes: dailyGoalMinutes)
    }

    private var supportingText: String {
        if monthlyGoal > 0 {
            let base = "of \(monthlyGoal) \(monthlyGoal == 1 ? "book" : "books") this month"
            return streak > 0 ? "\(base) · \(streak) day streak" : base
        }
        let goal = dailyGoalMinutes > 0 ? "of \(dailyGoalMinutes) min today" : "min today"
        return streak > 0 ? "\(goal) · \(streak) day streak" : goal
    }
}
