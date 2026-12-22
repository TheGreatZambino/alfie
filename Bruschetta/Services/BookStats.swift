import Foundation

/// One finished-or-in-progress read reduced to plain values, so the stats below stay free of
/// SwiftData and are easy to test.
struct ReadRecord: Equatable {
    let bookKey: String
    let title: String
    let author: String
    let genres: [String]
    let pageCount: Int
    let publicationYear: Int
    /// `BookFormat` raw value: "print", "ebook" or "audio".
    let format: String
    let halfStarRating: Int
    /// Nil unless the read is finished.
    let finish: Date?
    /// Days from start to finish, nil unless both are known exactly.
    let daysToFinish: Int?
}

struct NamedCount: Equatable {
    let name: String
    let count: Int
}

enum BookStats {
    static let noGenre = "No genre"

    // MARK: - Selecting

    /// Reads finished in `year`.
    static func finished(_ reads: [ReadRecord], in year: Int, calendar: Calendar = .current) -> [ReadRecord] {
        reads.filter { read in
            guard let finish = read.finish else { return false }
            return calendar.component(.year, from: finish) == year
        }
    }

    /// Books finished in the calendar year and month containing `now`.
    static func finishedCounts(_ reads: [ReadRecord], now: Date = Date(), calendar: Calendar = .current) -> (year: Int, month: Int) {
        var year = 0, month = 0
        for finish in reads.compactMap(\.finish) where calendar.isDate(finish, equalTo: now, toGranularity: .year) {
            year += 1
            if calendar.isDate(finish, equalTo: now, toGranularity: .month) { month += 1 }
        }
        return (year, month)
    }

    // MARK: - Totals

    /// Books finished in each month, January first.
    static func monthlyCounts(_ reads: [ReadRecord], year: Int, calendar: Calendar = .current) -> [Int] {
        var counts = Array(repeating: 0, count: 12)
        for read in finished(reads, in: year, calendar: calendar) {
            counts[calendar.component(.month, from: read.finish!) - 1] += 1
        }
        return counts
    }

    /// Pages of the books finished in each month, January first.
    static func monthlyPages(_ reads: [ReadRecord], year: Int, calendar: Calendar = .current) -> [Int] {
        var pages = Array(repeating: 0, count: 12)
        for read in finished(reads, in: year, calendar: calendar) {
            pages[calendar.component(.month, from: read.finish!) - 1] += read.pageCount
        }
        return pages
    }

    // MARK: - Ratings

    struct RatingSummary: Equatable {
        /// Average rating in stars (0.5 steps), nil when nothing is rated.
        let average: Double?
        let ratedCount: Int
        let totalCount: Int
        /// Reads at each half-star: index 0 is half a star, index 9 is five stars.
        let histogram: [Int]
    }

    static func ratings(_ reads: [ReadRecord]) -> RatingSummary {
        var histogram = Array(repeating: 0, count: 10)
        var sum = 0
        var rated = 0
        for read in reads where (1...10).contains(read.halfStarRating) {
            histogram[read.halfStarRating - 1] += 1
            sum += read.halfStarRating
            rated += 1
        }
        let average = rated > 0 ? Double(sum) / Double(rated) / 2 : nil
        return RatingSummary(average: average, ratedCount: rated, totalCount: reads.count, histogram: histogram)
    }

    // MARK: - Genres and authors

    /// How many reads touch each genre, most common first. A read with several genres counts once in each.
    static func genreCounts(_ reads: [ReadRecord]) -> [NamedCount] {
        var counts: [String: Int] = [:]
        for read in reads {
            let genres = read.genres.isEmpty ? [noGenre] : read.genres
            for genre in Set(genres) { counts[genre, default: 0] += 1 }
        }
        return sorted(counts)
    }

    struct AuthorSummary: Equatable {
        let distinctCount: Int
        /// Authors in this year with no finished read before it.
        let newCount: Int
        let top: [NamedCount]
    }

    static func authors(yearReads: [ReadRecord], allReads: [ReadRecord], year: Int, calendar: Calendar = .current) -> AuthorSummary {
        var counts: [String: Int] = [:]
        for read in yearReads where !read.author.isEmpty { counts[read.author, default: 0] += 1 }
        let earlier = Set(allReads.compactMap { read -> String? in
            guard let finish = read.finish, calendar.component(.year, from: finish) < year else { return nil }
            return read.author
        })
        let newCount = counts.keys.filter { !earlier.contains($0) }.count
        return AuthorSummary(distinctCount: counts.count, newCount: newCount, top: sorted(counts))
    }

    // MARK: - Finish speed

    struct FinishSpeed: Equatable {
        /// Median days to finish, nil when no read has exact dates.
        let typicalDays: Int?
        let fastest: ReadRecord?
        let slowest: ReadRecord?
        let withinAWeek: Int
    }

    static func finishSpeed(_ reads: [ReadRecord]) -> FinishSpeed {
        let timed = reads.filter { $0.daysToFinish != nil }
        let days = timed.compactMap(\.daysToFinish).sorted()
        var typical: Int?
        if !days.isEmpty {
            let mid = days.count / 2
            typical = days.count % 2 == 1 ? days[mid] : Int((Double(days[mid - 1] + days[mid]) / 2).rounded())
        }
        return FinishSpeed(
            typicalDays: typical,
            fastest: timed.min { $0.daysToFinish! < $1.daysToFinish! },
            slowest: timed.max { $0.daysToFinish! < $1.daysToFinish! },
            withinAWeek: days.filter { $0 <= 7 }.count
        )
    }

    // MARK: - When written, and formats

    struct DecadeSummary: Equatable {
        /// Reads per decade (1990, 2000, …), oldest first.
        let counts: [NamedCount]
        let mostCommon: String?
        let oldest: ReadRecord?
    }

    static func decades(_ reads: [ReadRecord]) -> DecadeSummary {
        let dated = reads.filter { $0.publicationYear > 0 }
        var counts: [Int: Int] = [:]
        for read in dated { counts[read.publicationYear / 10 * 10, default: 0] += 1 }
        let ordered = counts.keys.sorted().map { NamedCount(name: "\($0)s", count: counts[$0]!) }
        let top = counts.max { lhs, rhs in lhs.value == rhs.value ? lhs.key > rhs.key : lhs.value < rhs.value }
        return DecadeSummary(counts: ordered, mostCommon: top.map { "\($0.key)s" },
                             oldest: dated.min { $0.publicationYear < $1.publicationYear })
    }

    /// Reads per format ("print", "ebook", "audio"), including zeros, in that order.
    static func formats(_ reads: [ReadRecord]) -> [NamedCount] {
        ["print", "ebook", "audio"].map { format in
            NamedCount(name: format, count: reads.filter { $0.format == format }.count)
        }
    }

    // MARK: - Goals

    enum Pace: Equatable {
        case noGoal
        case done
        case ahead(Int)
        case onPace
        case behind(Int)
    }

    /// Compares books finished with a straight-line pace toward `goal`, given how much of the
    /// period (0...1) has passed. Within one book either way counts as on pace.
    static func pace(done: Int, goal: Int, fractionElapsed: Double) -> Pace {
        guard goal > 0 else { return .noGoal }
        if done >= goal { return .done }
        let gap = Double(done) - Double(goal) * min(max(fractionElapsed, 0), 1)
        if gap >= 1 { return .ahead(Int(gap)) }
        if gap <= -1 { return .behind(Int(-gap)) }
        return .onPace
    }

    static func yearFraction(of date: Date, calendar: Calendar = .current) -> Double {
        guard let day = calendar.ordinality(of: .day, in: .year, for: date),
              let days = calendar.range(of: .day, in: .year, for: date)?.count else { return 0 }
        return Double(day) / Double(days)
    }

    static func monthFraction(of date: Date, calendar: Calendar = .current) -> Double {
        guard let days = calendar.range(of: .day, in: .month, for: date)?.count else { return 0 }
        return Double(calendar.component(.day, from: date)) / Double(days)
    }

    // MARK: - Helpers

    private static func sorted(_ counts: [String: Int]) -> [NamedCount] {
        counts.map { NamedCount(name: $0.key, count: $0.value) }
            .sorted { $0.count == $1.count ? $0.name.localizedStandardCompare($1.name) == .orderedAscending : $0.count > $1.count }
    }
}
