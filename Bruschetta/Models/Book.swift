import Foundation
import SwiftData

enum ReadingStatus: String, CaseIterable, Identifiable {
    case wantToRead, reading, finished, stopped

    var id: String { rawValue }

    /// The states a single read can be in. "Want to read" is a shelf, not a read.
    static let readStates: [ReadingStatus] = [.reading, .finished, .stopped]

    var displayName: String {
        switch self {
        case .wantToRead: return "Want to read"
        case .reading: return "Reading"
        case .finished: return "Finished"
        case .stopped: return "Stopped"
        }
    }

    var icon: String {
        switch self {
        case .wantToRead: return "bookmark"
        case .reading: return "book"
        case .finished: return "checkmark.circle"
        case .stopped: return "pause.circle"
        }
    }
}

enum BookFormat: String, CaseIterable, Identifiable {
    case print, ebook, audio

    var id: String { rawValue }
    var displayName: String { rawValue.capitalized }

    var icon: String {
        switch self {
        case .print: return "book.closed"
        case .ebook: return "ipad"
        case .audio: return "headphones"
        }
    }
}

/// How exactly a finish date is known, so "sometime in 2023" can be recorded honestly.
enum DatePrecision: String, CaseIterable, Identifiable {
    case day, month, year

    var id: String { rawValue }
    var displayName: String { rawValue.capitalized }
}

enum BookSort: String, CaseIterable, Identifiable {
    case title, author, dateAdded, rating

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .title: return "Title (A–Z)"
        case .author: return "Author (A–Z)"
        case .dateAdded: return "Date added (newest)"
        case .rating: return "Rating (highest)"
        }
    }
}

/// A book in the library: its metadata plus every time the user has read it (`reads`).
/// Status and rating are derived from the reads, so a re-read or a second format is just
/// another `BookRead`.
@Model
final class Book {
    var title: String = ""
    var author: String = ""
    var seriesName: String = ""
    var seriesNumber: Double?
    var pageCount: Int = 0
    /// Length of the audiobook in minutes, 0 if unknown.
    var audioMinutes: Int = 0
    var publicationYear: Int = 0
    var isbn: String = ""
    /// Open Library work key, e.g. `/works/OL45883W`. Empty for manually added books.
    var openLibraryKey: String = ""
    /// Open Library cover id, used to offer alternate covers.
    var coverID: Int = 0
    @Attribute(.externalStorage) var coverData: Data?
    /// Comma-separated genres/subjects.
    var subjectsText: String = ""
    var isFavorite: Bool = false
    /// On the "Want to read" shelf. Cleared once a read is started.
    var onWantToRead: Bool = false
    var recommendedBy: String = ""
    var notes: String = ""
    var dateAdded: Date = Date()

    @Relationship(deleteRule: .cascade, inverse: \BookRead.book)
    var reads: [BookRead]? = []

    @Relationship(deleteRule: .cascade, inverse: \ReadingSession.book)
    var sessions: [ReadingSession]? = []

    var lists: [BookList]? = []

    init(title: String, author: String = "") {
        self.title = title
        self.author = author
    }

    // MARK: - Derived state

    var allReads: [BookRead] { reads ?? [] }

    /// Newest first, by finish date then start date.
    var sortedReads: [BookRead] {
        allReads.sorted { $0.sortDate > $1.sortDate }
    }

    /// The read in progress, if any (the most recently started).
    var currentRead: BookRead? {
        allReads.filter { $0.status == .reading }.max { $0.sortDate < $1.sortDate }
    }

    var finishedReads: [BookRead] { allReads.filter { $0.status == .finished } }

    var status: ReadingStatus {
        if currentRead != nil { return .reading }
        if !finishedReads.isEmpty { return .finished }
        if allReads.contains(where: { $0.status == .stopped }) { return .stopped }
        return .wantToRead
    }

    /// Rating of the most recent rated read, in half-stars (0 = unrated).
    var halfStarRating: Int {
        sortedReads.first(where: { $0.halfStarRating > 0 })?.halfStarRating ?? 0
    }

    var rating: Double { Double(halfStarRating) / 2 }

    var currentPage: Int { currentRead?.currentPage ?? 0 }

    var progressFraction: Double {
        guard pageCount > 0 else { return 0 }
        return min(1, Double(currentPage) / Double(pageCount))
    }

    var genres: [String] {
        subjectsText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    var seriesLabel: String {
        guard !seriesName.isEmpty else { return "" }
        guard let number = seriesNumber else { return seriesName }
        return "\(seriesName) #\(number.formatted(.number.precision(.fractionLength(0...1))))"
    }

    // MARK: - Changing state

    /// Starts a new read (a first read or a re-read) and takes the book off Want to Read.
    @discardableResult
    func startRead(status: ReadingStatus = .reading, format: BookFormat = .print,
                   on date: Date = Date(), in context: ModelContext) -> BookRead {
        let read = BookRead(status: status, startDate: date, format: format)
        context.insert(read)
        read.book = self
        onWantToRead = false
        if status == .finished {
            read.finishDate = date
            if pageCount > 0 { read.currentPage = pageCount }
        }
        return read
    }

    /// Puts a new book where the user asked: on the shelf, or into a first read.
    func place(as status: ReadingStatus, in context: ModelContext) {
        if status == .wantToRead {
            onWantToRead = true
        } else {
            startRead(status: status, in: context)
        }
    }

    // MARK: - Filtering

    /// The books matching every active filter, in the requested order.
    static func filtered(_ books: [Book], search: String = "", status: ReadingStatus? = nil,
                         favoritesOnly: Bool = false, sort: BookSort = .title) -> [Book] {
        let query = search.trimmingCharacters(in: .whitespaces)
        return books
            .filter { book in
                (status.map { book.status == $0 } ?? true)
                    && (!favoritesOnly || book.isFavorite)
                    && (query.isEmpty
                        || book.title.localizedStandardContains(query)
                        || book.author.localizedStandardContains(query)
                        || book.seriesName.localizedStandardContains(query))
            }
            .sorted { lhs, rhs in
                switch sort {
                case .title: return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
                case .author: return lhs.author.localizedStandardCompare(rhs.author) == .orderedAscending
                case .dateAdded: return lhs.dateAdded > rhs.dateAdded
                case .rating: return lhs.halfStarRating > rhs.halfStarRating
                }
            }
    }
}

/// One pass through a book: a first read, a re-read, or a different format.
@Model
final class BookRead {
    var statusRaw: String = ReadingStatus.reading.rawValue
    var formatRaw: String = BookFormat.print.rawValue
    var startDate: Date?
    var finishDate: Date?
    var finishPrecisionRaw: String = DatePrecision.day.rawValue
    /// Rating in half-stars, 0 (unrated) through 10.
    var halfStarRating: Int = 0
    var currentPage: Int = 0
    var book: Book?

    init(status: ReadingStatus = .reading, startDate: Date? = Date(), format: BookFormat = .print) {
        self.statusRaw = status.rawValue
        self.startDate = startDate
        self.formatRaw = format.rawValue
    }

    var status: ReadingStatus {
        get { ReadingStatus(rawValue: statusRaw) ?? .reading }
        set { statusRaw = newValue.rawValue }
    }

    var format: BookFormat {
        get { BookFormat(rawValue: formatRaw) ?? .print }
        set { formatRaw = newValue.rawValue }
    }

    var finishPrecision: DatePrecision {
        get { DatePrecision(rawValue: finishPrecisionRaw) ?? .day }
        set { finishPrecisionRaw = newValue.rawValue }
    }

    var sortDate: Date { finishDate ?? startDate ?? .distantPast }

    /// Days from start to finish, for finish-speed stats. Nil unless both dates are known exactly.
    var daysToFinish: Int? {
        guard status == .finished, finishPrecision == .day, let startDate, let finishDate else { return nil }
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: startDate),
                                                   to: Calendar.current.startOfDay(for: finishDate)).day ?? 0
        return max(days, 0) + 1
    }

    /// Moves the read to a new status, stamping a finish date the first time it applies.
    func setStatus(_ newStatus: ReadingStatus, pageCount: Int, on date: Date = Date()) {
        status = newStatus
        switch newStatus {
        case .finished:
            if startDate == nil { startDate = date }
            if finishDate == nil { finishDate = date }
            if pageCount > 0 { currentPage = pageCount }
        case .reading:
            finishDate = nil
        case .stopped, .wantToRead:
            break
        }
    }

    var dateRangeText: String {
        let start = startDate?.formatted(date: .abbreviated, time: .omitted)
        let end: String? = {
            guard let finishDate else { return nil }
            switch finishPrecision {
            case .day: return finishDate.formatted(date: .abbreviated, time: .omitted)
            case .month: return finishDate.formatted(.dateTime.month(.wide).year())
            case .year: return finishDate.formatted(.dateTime.year())
            }
        }()
        switch (start, end) {
        case let (start?, end?): return start == end ? start : "\(start) – \(end)"
        case let (start?, nil): return "Started \(start)"
        case let (nil, end?): return "Finished \(end)"
        default: return "No dates"
        }
    }
}

/// One sitting of reading, logged from the timer, the "I read today" button, or by hand.
@Model
final class ReadingSession {
    var date: Date = Date()
    var pagesRead: Int = 0
    var minutes: Int = 0
    var book: Book?

    init(date: Date = Date(), pagesRead: Int = 0, minutes: Int = 0, book: Book? = nil) {
        self.date = date
        self.pagesRead = pagesRead
        self.minutes = minutes
        self.book = book
    }
}

/// A user-made collection of books ("Summer 2026", "Book club").
@Model
final class BookList {
    var name: String = ""
    var createdAt: Date = Date()

    @Relationship(inverse: \Book.lists)
    var books: [Book]? = []

    init(name: String) {
        self.name = name
    }
}
