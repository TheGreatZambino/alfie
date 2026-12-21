import Foundation

extension Book {
    /// Every read of this book as plain values for `BookStats`.
    var readRecords: [ReadRecord] {
        allReads.map { read in
            ReadRecord(
                bookKey: "\(title)|\(author)",
                title: title,
                author: author,
                genres: genres,
                pageCount: pageCount,
                publicationYear: publicationYear,
                format: read.formatRaw,
                halfStarRating: read.halfStarRating,
                finish: read.status == .finished ? read.finishDate : nil,
                daysToFinish: read.daysToFinish
            )
        }
    }
}

/// The goals a reader can set, in books. Stored in `AppStorage`; 0 means no goal.
enum BookGoalKeys {
    static let yearly = "bookYearlyGoal"
    static let monthly = "bookMonthlyGoal"
    static let dailyMinutes = "bookDailyGoalMinutes"
}
