import Testing
import Foundation
import SwiftData
@testable import Bruschetta

struct ReadingStatsTests {
    private let calendar = Calendar(identifier: .gregorian)

    private func day(_ offset: Int, from today: Date) -> Date {
        calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: today))!
    }

    @Test func streakCountsConsecutiveDaysEndingToday() {
        let today = Date()
        let days = Set([0, -1, -2].map { day($0, from: today) })
        #expect(ReadingStats.currentStreak(days: days, today: today, calendar: calendar) == 3)
    }

    @Test func streakSurvivesUntilTodayIsMissedEntirely() {
        let today = Date()
        let days = Set([-1, -2].map { day($0, from: today) })
        #expect(ReadingStats.currentStreak(days: days, today: today, calendar: calendar) == 2)
    }

    @Test func streakBreaksAfterAMissedDay() {
        let today = Date()
        let days = Set([-2, -3].map { day($0, from: today) })
        #expect(ReadingStats.currentStreak(days: days, today: today, calendar: calendar) == 0)
    }

    @Test func longestStreakFindsTheBestRun() {
        let today = Date()
        let days = Set([0, -1, -5, -6, -7, -8].map { day($0, from: today) })
        #expect(ReadingStats.longestStreak(days: days, calendar: calendar) == 4)
    }

    @Test func goalProgressIsCappedAndZeroWithoutAGoal() {
        #expect(ReadingStats.goalProgress(minutesToday: 10, goalMinutes: 0) == 0)
        #expect(ReadingStats.goalProgress(minutesToday: 15, goalMinutes: 30) == 0.5)
        #expect(ReadingStats.goalProgress(minutesToday: 90, goalMinutes: 30) == 1)
    }
}

@MainActor
struct BookReadTests {
    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(for: Book.self, BookRead.self, ReadingSession.self, BookList.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        return ModelContext(container)
    }

    @Test func newBookStartsOnWantToReadWithNoReads() throws {
        let context = try makeContext()
        let book = Book(title: "Dune")
        context.insert(book)
        book.place(as: .wantToRead, in: context)
        #expect(book.status == .wantToRead)
        #expect(book.allReads.isEmpty)
    }

    @Test func startingAReadMovesBookOffTheShelf() throws {
        let context = try makeContext()
        let book = Book(title: "Dune")
        context.insert(book)
        book.place(as: .wantToRead, in: context)
        book.startRead(in: context)
        #expect(book.status == .reading)
        #expect(!book.onWantToRead)
    }

    @Test func rereadingAFinishedBookShowsReading() throws {
        let context = try makeContext()
        let book = Book(title: "Dune")
        book.pageCount = 400
        context.insert(book)
        let first = book.startRead(status: .finished, in: context)
        first.halfStarRating = 9
        #expect(book.status == .finished)
        #expect(book.halfStarRating == 9)
        #expect(first.currentPage == 400)
        book.startRead(in: context)
        #expect(book.status == .reading)
        #expect(book.finishedReads.count == 1)
    }

    @Test func daysToFinishIsInclusiveOfBothDays() {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: Date())
        let read = BookRead(status: .finished, startDate: start)
        read.finishDate = calendar.date(byAdding: .day, value: 7, to: start)
        #expect(read.daysToFinish == 8)
        read.finishPrecision = .month
        #expect(read.daysToFinish == nil)
    }
}

struct BookExportAndCoverTests {
    @Test func coverParsingKeepsOrderDropsMissingAndDuplicates() {
        let json = #"{"entries":[{"covers":[111,-1]},{"title":"no covers"},{"covers":[222,111,333]}]}"#
        #expect(OpenLibraryService.parseCoverIDs(from: Data(json.utf8)) == [111, 222, 333])
    }

    @Test func coverParsingToleratesGarbage() {
        #expect(OpenLibraryService.parseCoverIDs(from: Data("not json".utf8)).isEmpty)
    }

    @MainActor
    @Test func booksCSVEscapesFieldsAndListsReadsAndSessions() throws {
        let container = try ModelContainer(for: Book.self, BookRead.self, ReadingSession.self, BookList.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        let book = Book(title: "Dune, Messiah", author: "Frank Herbert")
        book.notes = "He said \"wow\""
        context.insert(book)
        let read = book.startRead(status: .finished, in: context)
        read.halfStarRating = 9
        let session = ReadingSession(pagesRead: 12, minutes: 30)
        context.insert(session)
        session.book = book

        let csv = DataExportService.booksCSV(books: [book])
        #expect(csv.contains("\"Dune, Messiah\""))
        #expect(csv.contains("\"He said \"\"wow\"\"\""))
        #expect(csv.contains("Reads\n"))
        #expect(csv.contains("4.5"))
        #expect(csv.contains(",30,12"))
    }
}

struct BookStatsTests {
    private let calendar = Calendar(identifier: .gregorian)

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    private func read(_ title: String, _ author: String, genres: [String] = [], pages: Int = 100, year: Int = 2000,
                      format: String = "print", rating: Int = 0, finish: Date?, days: Int? = nil) -> ReadRecord {
        ReadRecord(bookKey: title + author, title: title, author: author, genres: genres, pageCount: pages,
                   publicationYear: year, format: format, halfStarRating: rating, finish: finish, daysToFinish: days)
    }

    private var sample: [ReadRecord] {
        [
            read("A", "X", genres: ["Fantasy", "Adventure"], pages: 500, year: 2018, format: "ebook", rating: 10, finish: date(2026, 1, 10), days: 8),
            read("B", "X", genres: ["Fantasy"], pages: 300, year: 2011, format: "ebook", rating: 9, finish: date(2026, 1, 20), days: 36),
            read("C", "Y", pages: 200, year: 2011, format: "audio", finish: date(2026, 3, 5), days: 21),
            read("D", "Z", pages: 400, year: 1995, finish: date(2025, 12, 31), days: 10),
            read("E", "Y", pages: 50, finish: nil)
        ]
    }

    @Test func onlyReadsFinishedInTheYearCount() {
        #expect(BookStats.finished(sample, in: 2026, calendar: calendar).count == 3)
        #expect(BookStats.monthlyCounts(sample, year: 2026, calendar: calendar) == [2, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        #expect(BookStats.monthlyPages(sample, year: 2026, calendar: calendar)[0] == 800)
    }

    @Test func ratingsAverageIgnoresUnratedBooks() {
        let summary = BookStats.ratings(BookStats.finished(sample, in: 2026, calendar: calendar))
        #expect(summary.average == 4.75)
        #expect(summary.ratedCount == 2)
        #expect(summary.totalCount == 3)
        #expect(summary.histogram[9] == 1 && summary.histogram[8] == 1)
    }

    @Test func genresCountOncePerBookAndNameMissingOnes() {
        let genres = BookStats.genreCounts(BookStats.finished(sample, in: 2026, calendar: calendar))
        #expect(genres.first == NamedCount(name: "Fantasy", count: 2))
        #expect(genres.contains(NamedCount(name: BookStats.noGenre, count: 1)))
    }

    @Test func authorsAreNewOnlyIfNotFinishedBeforeTheYear() {
        let yearReads = BookStats.finished(sample, in: 2026, calendar: calendar)
        #expect(BookStats.authors(yearReads: yearReads, allReads: sample, year: 2026, calendar: calendar).newCount == 2)
        let withHistory = sample + [read("Old", "Y", finish: date(2024, 5, 5))]
        #expect(BookStats.authors(yearReads: yearReads, allReads: withHistory, year: 2026, calendar: calendar).newCount == 1)
    }

    @Test func finishSpeedUsesTheMedian() {
        let speed = BookStats.finishSpeed(BookStats.finished(sample, in: 2026, calendar: calendar))
        #expect(speed.typicalDays == 21)
        #expect(speed.fastest?.title == "A")
        #expect(speed.slowest?.title == "B")
        #expect(BookStats.finishSpeed([]).typicalDays == nil)
    }

    @Test func formatsListEveryFormatEvenAtZero() {
        let formats = BookStats.formats(BookStats.finished(sample, in: 2026, calendar: calendar))
        #expect(formats == [NamedCount(name: "print", count: 0), NamedCount(name: "ebook", count: 2), NamedCount(name: "audio", count: 1)])
    }

    @Test func paceComparesAgainstAStraightLine() {
        #expect(BookStats.pace(done: 0, goal: 0, fractionElapsed: 0.5) == .noGoal)
        #expect(BookStats.pace(done: 12, goal: 12, fractionElapsed: 0.1) == .done)
        #expect(BookStats.pace(done: 6, goal: 12, fractionElapsed: 0.5) == .onPace)
        #expect(BookStats.pace(done: 9, goal: 12, fractionElapsed: 0.5) == .ahead(3))
        #expect(BookStats.pace(done: 2, goal: 12, fractionElapsed: 0.5) == .behind(4))
    }
}
