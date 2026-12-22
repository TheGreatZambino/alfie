import Testing
import Foundation
@testable import Bruschetta

struct GoodreadsImportTests {
    static let csv = #"""
    Book Id,Title,Author,ISBN,ISBN13,My Rating,Number of Pages,Binding,Original Publication Year,Date Read,Date Added,Bookshelves,Exclusive Shelf,My Review
    1,"Dune (Dune, #1)",Frank Herbert,"=""0441172717""","=""9780441172716""",5,612,Paperback,1965,2023/05/14,2022/01/02,"sci-fi, favorites",read,Loved it
    2,Project Hail Mary,Andy Weir,"=""""","=""""",0,476,Kindle Edition,2021,,2024/03/01,to-read,to-read,
    """#

    @Test func parsesRows() throws {
        let (books, invalid) = try GoodreadsImportService.parse(Self.csv)
        #expect(invalid == 0)
        #expect(books.count == 2)
        #expect(books[0].title == "Dune")
        #expect(books[0].seriesName == "Dune")
        #expect(books[0].seriesNumber == 1)
        #expect(books[0].isbn == "9780441172716")
        #expect(books[0].status == .finished)
        #expect(books[0].rating == 5)
        #expect(books[0].genres == ["sci-fi", "favorites"])
        #expect(books[1].status == .wantToRead)
        #expect(books[1].format == .ebook)
    }

    @Test func rejectsNonGoodreadsCSV() {
        #expect(throws: GoodreadsImportService.ImportError.self) {
            try GoodreadsImportService.parse("Name,Amount\nRent,100")
        }
    }
}
