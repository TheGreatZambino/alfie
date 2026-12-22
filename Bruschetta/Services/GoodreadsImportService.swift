import Foundation
import SwiftData

/// Imports a library from a Goodreads export (My Books → Import and export → Export Library).
///
/// Columns are matched by header name. `Title` is required. Shelves map to reading status
/// (`read` → finished, `currently-reading` → reading, `to-read` → want to read), ratings
/// become half-stars, and `Date Read` / `Date Added` carry over. Books already in the app
/// (same title and author) are skipped, so re-importing a newer export is safe.
enum GoodreadsImportService {
    struct ParsedBook: Equatable {
        var title: String
        var author: String
        var seriesName: String
        var seriesNumber: Double?
        var isbn: String
        var pageCount: Int
        var publicationYear: Int
        var format: BookFormat
        var status: ReadingStatus
        /// Whole stars, 0 = unrated.
        var rating: Int
        var dateRead: Date?
        var dateAdded: Date?
        var genres: [String]
        var review: String
    }

    struct Result: Equatable {
        var imported = 0
        var skippedDuplicates = 0
        var invalidRows = 0

        var summary: String {
            var parts = ["Imported \(imported) book\(imported == 1 ? "" : "s")."]
            if skippedDuplicates > 0 { parts.append("Skipped \(skippedDuplicates) already in the app.") }
            if invalidRows > 0 { parts.append("Skipped \(invalidRows) row\(invalidRows == 1 ? "" : "s") with no title.") }
            return parts.joined(separator: " ")
        }
    }

    enum ImportError: LocalizedError {
        case unreadable
        case notGoodreads

        var errorDescription: String? {
            switch self {
            case .unreadable: return "That file couldn't be read as text."
            case .notGoodreads: return "This doesn't look like a Goodreads export. Export your library from goodreads.com/review/import and choose that CSV."
            }
        }
    }

    // MARK: - Import

    @MainActor
    static func importBooks(from url: URL, into context: ModelContext) throws -> Result {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        guard let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1)
        else { throw ImportError.unreadable }

        let (books, invalid) = try parse(text)
        return apply(books, invalidRows: invalid, to: context)
    }

    @MainActor
    static func apply(_ parsed: [ParsedBook], invalidRows: Int = 0, to context: ModelContext) -> Result {
        var result = Result(invalidRows: invalidRows)
        let existing = (try? context.fetch(FetchDescriptor<Book>())) ?? []
        var known = Set(existing.map { key(title: $0.title, author: $0.author) })

        for item in parsed {
            let k = key(title: item.title, author: item.author)
            guard !known.contains(k) else {
                result.skippedDuplicates += 1
                continue
            }
            known.insert(k)

            let book = Book(title: item.title, author: item.author)
            book.seriesName = item.seriesName
            book.seriesNumber = item.seriesNumber
            book.isbn = item.isbn
            book.pageCount = item.pageCount
            book.publicationYear = item.publicationYear
            book.subjectsText = item.genres.joined(separator: ", ")
            book.notes = item.review
            if let added = item.dateAdded { book.dateAdded = added }
            context.insert(book)

            switch item.status {
            case .wantToRead:
                book.onWantToRead = true
            case .reading:
                book.startRead(status: .reading, format: item.format, on: item.dateAdded ?? Date(), in: context)
            case .finished, .stopped:
                let date = item.dateRead ?? item.dateAdded ?? Date()
                let read = book.startRead(status: item.status, format: item.format, on: date, in: context)
                read.rating(item.rating)
                // Goodreads only knows when a book was finished, not started.
                read.startDate = nil
                if item.dateRead == nil { read.finishDate = item.status == .finished ? date : nil }
            }
            result.imported += 1
        }

        try? context.save()
        return result
    }

    private static func key(title: String, author: String) -> String {
        "\(title.lowercased())|\(author.lowercased())"
    }

    // MARK: - Parsing

    static func parse(_ text: String) throws -> (books: [ParsedBook], invalidRows: Int) {
        let rows = BillImportService.csvRows(text)
        guard let headerRow = rows.first else { throw ImportError.notGoodreads }
        let headers = headerRow.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        func column(_ names: String...) -> Int? { names.compactMap { headers.firstIndex(of: $0) }.first }

        // "Exclusive Shelf" is specific to Goodreads, so it guards against other CSVs.
        guard let titleCol = column("title"), let shelfCol = column("exclusive shelf") else {
            throw ImportError.notGoodreads
        }
        let authorCol = column("author")
        let isbn13Col = column("isbn13")
        let isbnCol = column("isbn")
        let ratingCol = column("my rating")
        let pagesCol = column("number of pages")
        let bindingCol = column("binding")
        let yearCol = column("original publication year")
        let yearFallbackCol = column("year published")
        let readCol = column("date read")
        let addedCol = column("date added")
        let shelvesCol = column("bookshelves")
        let reviewCol = column("my review")

        var books: [ParsedBook] = []
        var invalid = 0

        for row in rows.dropFirst() {
            if row.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) { continue }

            func field(_ index: Int?) -> String {
                guard let index, index < row.count else { return "" }
                return row[index].trimmingCharacters(in: .whitespacesAndNewlines)
            }

            let rawTitle = field(titleCol)
            guard !rawTitle.isEmpty else {
                invalid += 1
                continue
            }
            let (title, series, number) = splitSeries(rawTitle)

            let status: ReadingStatus
            switch field(shelfCol).lowercased() {
            case "read": status = .finished
            case "currently-reading": status = .reading
            case "did-not-finish", "dnf", "abandoned": status = .stopped
            default: status = .wantToRead
            }

            let binding = field(bindingCol).lowercased()
            let format: BookFormat = binding.contains("audio") ? .audio
                : (binding.contains("kindle") || binding.contains("ebook") || binding.contains("e-book")) ? .ebook
                : .print

            let year = Int(field(yearCol)) ?? Int(field(yearFallbackCol)) ?? 0
            let builtInShelves: Set<String> = ["read", "currently-reading", "to-read"]
            let genres = field(shelvesCol).split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty && !builtInShelves.contains($0.lowercased()) }

            books.append(ParsedBook(
                title: title,
                author: field(authorCol),
                seriesName: series,
                seriesNumber: number,
                isbn: cleanISBN(field(isbn13Col)).nonEmpty ?? cleanISBN(field(isbnCol)),
                pageCount: Int(field(pagesCol)) ?? 0,
                publicationYear: year,
                format: format,
                status: status,
                rating: min(max(Int(field(ratingCol)) ?? 0, 0), 5),
                dateRead: parseDate(field(readCol)),
                dateAdded: parseDate(field(addedCol)),
                genres: genres,
                review: field(reviewCol)
            ))
        }
        return (books, invalid)
    }

    /// Goodreads wraps ISBNs as `="0123456789"` to protect them in spreadsheets.
    static func cleanISBN(_ string: String) -> String {
        string.filter { $0.isNumber || $0 == "X" || $0 == "x" }
    }

    /// Splits "Title (Series Name, #3)" into its parts. Leaves titles without a series alone.
    static func splitSeries(_ raw: String) -> (title: String, series: String, number: Double?) {
        guard raw.hasSuffix(")"), let open = raw.lastIndex(of: "(") else { return (raw, "", nil) }
        let inside = String(raw[raw.index(after: open)..<raw.index(before: raw.endIndex)])
        guard let hash = inside.lastIndex(of: "#") else { return (raw, "", nil) }
        let numberText = inside[inside.index(after: hash)...].trimmingCharacters(in: .whitespaces)
        guard let number = Double(numberText) else { return (raw, "", nil) }
        var series = String(inside[..<hash]).trimmingCharacters(in: .whitespaces)
        if series.hasSuffix(",") { series.removeLast() }
        let title = String(raw[..<open]).trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty, !series.isEmpty else { return (raw, "", nil) }
        return (title, series, number)
    }

    /// Goodreads dates look like `2023/05/14`.
    static func parseDate(_ string: String) -> Date? {
        guard !string.isEmpty else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for format in ["yyyy/MM/dd", "yyyy-MM-dd", "MM/dd/yyyy"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: string) { return date }
        }
        return nil
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}

private extension BookRead {
    func rating(_ stars: Int) { halfStarRating = stars * 2 }
}
