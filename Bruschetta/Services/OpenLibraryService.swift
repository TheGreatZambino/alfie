import Foundation

/// A book returned by an Open Library search, before the user adds it to their library.
struct BookSearchResult: Identifiable, Hashable, Sendable {
    let key: String
    let title: String
    let author: String
    let firstPublishYear: Int?
    let pageCount: Int
    let isbn: String
    let coverID: Int
    let subjects: [String]

    var id: String { key }

    var coverURL: URL? { OpenLibraryService.coverURL(coverID: coverID, size: .medium) }
}

/// Searches Open Library (https://openlibrary.org/dev/docs/api/search). No key is needed; the
/// service asks clients to identify themselves and to avoid bulk or rapid-fire requests, so
/// callers should debounce and results are cached for the session.
actor OpenLibraryService {
    static let shared = OpenLibraryService()

    enum CoverSize: String { case small = "S", medium = "M", large = "L" }

    static func coverURL(coverID: Int, size: CoverSize) -> URL? {
        guard coverID > 0 else { return nil }
        return URL(string: "https://covers.openlibrary.org/b/id/\(coverID)-\(size.rawValue).jpg")
    }

    private struct Response: Decodable {
        struct Doc: Decodable {
            let key: String
            let title: String?
            let author_name: [String]?
            let first_publish_year: Int?
            let number_of_pages_median: Int?
            let isbn: [String]?
            let cover_i: Int?
            let subject: [String]?
        }
        let docs: [Doc]
    }

    private var cache: [String: [BookSearchResult]] = [:]
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func search(_ query: String) async throws -> [BookSearchResult] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return [] }
        let cacheKey = trimmed.lowercased()
        if let cached = cache[cacheKey] { return cached }

        var components = URLComponents(string: "https://openlibrary.org/search.json")!
        components.queryItems = [
            URLQueryItem(name: "q", value: trimmed),
            URLQueryItem(name: "limit", value: "20"),
            URLQueryItem(name: "fields", value: "key,title,author_name,first_publish_year,number_of_pages_median,isbn,cover_i,subject")
        ]
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 15
        request.setValue("AlfieTrack/1.0 (iOS book search)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        let decoded = try JSONDecoder().decode(Response.self, from: data)
        let results = decoded.docs.compactMap { doc -> BookSearchResult? in
            guard let title = doc.title, !title.isEmpty else { return nil }
            return BookSearchResult(
                key: doc.key,
                title: title,
                author: doc.author_name?.first ?? "",
                firstPublishYear: doc.first_publish_year,
                pageCount: doc.number_of_pages_median ?? 0,
                isbn: doc.isbn?.first ?? "",
                coverID: doc.cover_i ?? 0,
                subjects: Array((doc.subject ?? []).prefix(6))
            )
        }
        cache[cacheKey] = results
        return results
    }

    /// Cover ids from a work's editions, in order and without duplicates. Open Library marks a
    /// missing cover as -1, so only positive ids are kept.
    static func parseCoverIDs(from data: Data) -> [Int] {
        struct Editions: Decodable {
            struct Entry: Decodable { let covers: [Int]? }
            let entries: [Entry]
        }
        guard let decoded = try? JSONDecoder().decode(Editions.self, from: data) else { return [] }
        var seen = Set<Int>()
        return decoded.entries.flatMap { $0.covers ?? [] }.filter { $0 > 0 && seen.insert($0).inserted }
    }

    /// Covers from the different editions of a work, so the user can pick the one they own.
    func alternateCoverIDs(workKey: String) async throws -> [Int] {
        guard workKey.hasPrefix("/works/") else { return [] }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "openlibrary.org"
        components.path = workKey + "/editions.json"
        components.queryItems = [URLQueryItem(name: "limit", value: "40")]
        guard let url = components.url else { return [] }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("AlfieTrack/1.0 (iOS book search)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return Self.parseCoverIDs(from: data)
    }

    /// Downloads a cover image, returning nil on any failure (covers are optional).
    func downloadCover(coverID: Int) async -> Data? {
        guard let url = Self.coverURL(coverID: coverID, size: .large) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("AlfieTrack/1.0 (iOS book search)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, data.count > 1000 else { return nil }
        return data
    }
}
