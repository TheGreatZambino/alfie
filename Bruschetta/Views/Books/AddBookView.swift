import SwiftUI
import SwiftData

/// Add a book by searching Open Library, or by typing the details in by hand.
struct AddBookView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var results: [BookSearchResult] = []
    @State private var isSearching = false
    @State private var searchFailed = false
    @State private var status: ReadingStatus = .wantToRead
    @State private var addingKey: String?
    @State private var showManual = false
    @State private var showScanner = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Add as", selection: $status) {
                        ForEach(ReadingStatus.allCases) { Text($0.displayName).tag($0) }
                    }
                }

                Section("Results") {
                    if isSearching && results.isEmpty {
                        HStack { ProgressView(); Text("Searching…").foregroundStyle(Color.inkSecondary) }
                    } else if searchFailed {
                        Text("Couldn't reach Open Library. Check your connection, or add the book manually.")
                            .font(.rowDetail).foregroundStyle(Color.inkSecondary)
                    } else if results.isEmpty {
                        Text(query.trimmingCharacters(in: .whitespaces).count < 2
                             ? "Type a title, author, or ISBN."
                             : "No matches. Try fewer words, or add the book manually.")
                            .font(.rowDetail).foregroundStyle(Color.inkSecondary)
                    }
                    ForEach(results) { result in
                        Button { Task { await add(result) } } label: { ResultRow(result: result, isAdding: addingKey == result.key) }
                            .buttonStyle(.plain)
                            .disabled(addingKey != nil)
                    }
                }

                Section {
                    Button("Add manually", systemImage: "square.and.pencil") { showManual = true }
                        .tint(.books)
                } footer: {
                    Text("Book data from Open Library.")
                }
            }
            .navigationTitle("Add a book")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Title, author, or ISBN")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("Scan barcode", systemImage: "barcode.viewfinder") { showScanner = true }
                }
            }
            .task(id: query) { await runSearch() }
            .sheet(isPresented: $showScanner) {
                BarcodeScannerScreen { code in
                    query = "isbn:\(code)"
                }
            }
            .sheet(isPresented: $showManual) {
                ManualBookView(status: status) { dismiss() }
            }
        }
    }

    /// Waits for a pause in typing before hitting the network; `.task(id:)` cancels stale runs.
    private func runSearch() async {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        searchFailed = false
        guard trimmed.count >= 2 else { results = []; isSearching = false; return }
        isSearching = true
        try? await Task.sleep(for: .milliseconds(450))
        guard !Task.isCancelled else { return }
        do {
            let found = try await OpenLibraryService.shared.search(trimmed)
            guard !Task.isCancelled else { return }
            results = found
        } catch is CancellationError {
            return
        } catch {
            if Task.isCancelled { return }
            results = []
            searchFailed = true
        }
        isSearching = false
    }

    private func add(_ result: BookSearchResult) async {
        addingKey = result.key
        let cover = await OpenLibraryService.shared.downloadCover(coverID: result.coverID)
        let book = Book(title: result.title, author: result.author)
        book.pageCount = result.pageCount
        book.isbn = result.isbn
        book.openLibraryKey = result.key
        book.coverID = result.coverID
        book.coverData = cover
        book.subjectsText = result.subjects.joined(separator: ", ")
        book.publicationYear = result.firstPublishYear ?? 0
        modelContext.insert(book)
        book.place(as: status, in: modelContext)
        try? modelContext.save()
        addingKey = nil
        dismiss()
    }
}

private struct ResultRow: View {
    let result: BookSearchResult
    let isAdding: Bool

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: result.coverURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Color.booksTint
            }
            .frame(width: 40, height: 60)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(result.title).font(.rowTitle).foregroundStyle(Color.ink).lineLimit(2)
                Text([result.author, result.firstPublishYear.map(String.init)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.rowDetail).foregroundStyle(Color.inkSecondary).lineLimit(1)
                if result.pageCount > 0 {
                    Text("\(result.pageCount) pages").font(.rowDetail).foregroundStyle(Color.inkTertiary)
                }
            }
            Spacer()
            if isAdding { ProgressView() } else { Image(systemName: "plus.circle").foregroundStyle(Color.books) }
        }
        .contentShape(Rectangle())
    }
}

private struct ManualBookView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let status: ReadingStatus
    let onSaved: () -> Void

    @State private var title = ""
    @State private var author = ""
    @State private var pages = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $title)
                TextField("Author", text: $author)
                TextField("Pages", text: $pages).keyboardType(.numberPad)
            }
            .navigationTitle("New book")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { save() }
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func save() {
        let book = Book(title: title.trimmingCharacters(in: .whitespaces),
                        author: author.trimmingCharacters(in: .whitespaces))
        book.pageCount = Int(pages) ?? 0
        modelContext.insert(book)
        book.place(as: status, in: modelContext)
        try? modelContext.save()
        dismiss()
        onSaved()
    }
}
