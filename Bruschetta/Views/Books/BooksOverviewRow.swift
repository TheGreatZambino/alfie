import SwiftUI
import SwiftData

/// The Books card on the Overview: books finished against the monthly (or yearly) goal.
struct BooksOverviewRow: View {
    @Query private var reads: [BookRead]
    @AppStorage(BookGoalKeys.monthly) private var monthlyGoal = 0
    @AppStorage(BookGoalKeys.yearly) private var yearlyGoal = 0
    let action: () -> Void

    private func finished(in granularity: Calendar.Component) -> Int {
        reads.filter { read in
            guard read.status == .finished, let finish = read.finishDate else { return false }
            return Calendar.current.isDate(finish, equalTo: Date(), toGranularity: granularity)
        }.count
    }

    private var booksThisMonth: Int { finished(in: .month) }
    private var booksThisYear: Int { finished(in: .year) }

    /// Monthly goal wins when both are set; with neither, show this month's count.
    private var showsYear: Bool { monthlyGoal == 0 && yearlyGoal > 0 }

    var body: some View {
        PillarRow(
            pillar: .books,
            label: "READING",
            heroValue: "\(showsYear ? booksThisYear : booksThisMonth)",
            supporting: supportingText
        ) {
            SegmentedBar(segments: [.init(fraction: barFraction, color: .books)], trackColor: .booksTint)
        } action: {
            action()
        }
    }

    private var barFraction: Double {
        if monthlyGoal > 0 { return min(1, Double(booksThisMonth) / Double(monthlyGoal)) }
        if yearlyGoal > 0 { return min(1, Double(booksThisYear) / Double(yearlyGoal)) }
        return 0
    }

    private var supportingText: String {
        if monthlyGoal > 0 { return "of \(monthlyGoal) \(monthlyGoal == 1 ? "book" : "books") this month" }
        if yearlyGoal > 0 { return "of \(yearlyGoal) \(yearlyGoal == 1 ? "book" : "books") this year" }
        return booksThisMonth == 1 ? "book this month" : "books this month"
    }
}
