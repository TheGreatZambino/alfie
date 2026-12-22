import SwiftUI
import SwiftData
import UniformTypeIdentifiers

enum LibrarySection: String, CaseIterable, Identifiable {
    case books, series, authors, lists
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

/// The Books tab: reading goals, what's in progress, and the library.
struct BooksView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var books: [Book]
    @AppStorage("bookSort") private var sort: BookSort = .dateAdded
    @AppStorage(BookGoalKeys.yearly) private var yearlyGoal = 0
    @AppStorage(BookGoalKeys.monthly) private var monthlyGoal = 0
    @State private var section: LibrarySection = .books
    @State private var search = ""
    @State private var statusFilter: ReadingStatus?
    @State private var favoritesOnly = false
    @State private var showAdd = false
    @State private var showSettings = false
    @State private var showAddSession = false
    @State private var showGoals = false
    @State private var showGoodreadsImporter = false
    @State private var importMessage: String?
    @State private var timerBook: Book?
    @State private var bookToDelete: Book?

    private var visibleBooks: [Book] {
        Book.filtered(books, search: search, status: statusFilter, favoritesOnly: favoritesOnly, sort: sort)
    }

    private var currentlyReading: [Book] {
        books.filter { $0.status == .reading }.sorted { ($0.currentRead?.sortDate ?? .distantPast) > ($1.currentRead?.sortDate ?? .distantPast) }
    }

    private var finishedCounts: (year: Int, month: Int) {
        BookStats.finishedCounts(books.flatMap(\.readRecords))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    header
                    if books.isEmpty {
                        emptyState
                    } else {
                        goalsCard
                        if !currentlyReading.isEmpty { currentlyReadingSection }
                        Picker("Library", selection: $section) {
                            ForEach(LibrarySection.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        // Search only filters the book list, not series, authors, or lists.
                        if section == .books { searchField }
                        librarySection
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 90)
            }
            .background(Color.paper)
            .toolbar(.hidden, for: .navigationBar)
            .scrollDismissesKeyboard(.immediately)
            .onAppear { syncWidget() }
            .onChange(of: books.map(\.status)) { _, _ in syncWidget() }
            .onChange(of: finishedCounts.year) { _, _ in syncWidget() }
            .onChange(of: monthlyGoal) { _, _ in syncWidget() }
            .onChange(of: yearlyGoal) { _, _ in syncWidget() }
            .fileImporter(isPresented: $showGoodreadsImporter, allowedContentTypes: [.commaSeparatedText, .plainText]) { result in
                switch result {
                case .success(let url):
                    do {
                        importMessage = try GoodreadsImportService.importBooks(from: url, into: modelContext).summary
                    } catch {
                        importMessage = error.localizedDescription
                    }
                case .failure(let error):
                    importMessage = error.localizedDescription
                }
            }
            .alert("Goodreads Import", isPresented: Binding(get: { importMessage != nil }, set: { if !$0 { importMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(importMessage ?? "")
            }
            .sheet(isPresented: $showGoals) { BookGoalsView() }
            .sheet(isPresented: $showAdd) { AddBookView() }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showAddSession) { SessionEditorView() }
            .fullScreenCover(item: $timerBook) { ReadTimerView(book: $0) }
            .confirmationDialog("Delete this book?",
                                isPresented: Binding(get: { bookToDelete != nil }, set: { if !$0 { bookToDelete = nil } }),
                                titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if let book = bookToDelete {
                        modelContext.delete(book)
                        try? modelContext.save()
                    }
                    bookToDelete = nil
                }
            } message: {
                Text("This removes the book and its reading history from Alfie Track.")
            }
        }
    }

    // MARK: - Header and today

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text("BOOKS").eyebrowStyle(color: .books)
                Text(books.isEmpty ? "Your library" : "\(books.count) \(books.count == 1 ? "book" : "books")")
                    .font(.screenHeadline)
                    .foregroundStyle(Color.ink)
            }
            Spacer()
            NavigationLink { BookStatsView() } label: { Image(systemName: "chart.bar").frame(width: 36, height: 36) }
                .accessibilityLabel("Reading stats")
            Menu {
                Button { showAdd = true } label: { Label("Add book", systemImage: "plus") }
                Button { showGoodreadsImporter = true } label: {
                    Label("Import from Goodreads", systemImage: "square.and.arrow.down")
                }
            } label: { Image(systemName: "plus").frame(width: 36, height: 36) }
                .accessibilityLabel("Add book")
            Button { showSettings = true } label: { Image(systemName: "gearshape").frame(width: 36, height: 36) }
                .accessibilityLabel("Settings")
        }
        .foregroundStyle(Color.books)
    }

    /// Inline rather than `.searchable`, whose bottom search bar ends up underneath the
    /// full-screen Back button when Books isn't pinned as a tab.
    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.inkTertiary)
            TextField("Search your library", text: $search)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !search.isEmpty {
                Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .foregroundStyle(Color.inkTertiary)
                    .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.card, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.cardBorder, lineWidth: 1))
    }

    private var goalsCard: some View {
        let counts = finishedCounts
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("BOOKS READ").sectionLabelStyle()
                Spacer()
                Button { showGoals = true } label: {
                    Image(systemName: "target").frame(width: 32, height: 32).foregroundStyle(Color.books)
                }
                .accessibilityLabel("Reading goals")
            }
            if monthlyGoal == 0 && yearlyGoal == 0 {
                Text("\(counts.month) this month · \(counts.year) this year")
                    .font(.rowTitle).foregroundStyle(Color.ink)
                Button("Set a reading goal") { showGoals = true }
                    .buttonStyle(.bordered).tint(.books).font(.rowDetail)
            } else {
                if monthlyGoal > 0 { goalRow("This month", done: counts.month, goal: monthlyGoal) }
                if yearlyGoal > 0 { goalRow("This year", done: counts.year, goal: yearlyGoal) }
            }
        }
        .cardStyle(radius: 20)
    }

    private func goalRow(_ label: String, done: Int, goal: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label).font(.rowTitle).foregroundStyle(Color.ink)
                Spacer()
                Text("\(done) of \(goal)").font(.rowDetail).foregroundStyle(Color.inkSecondary)
            }
            ProgressView(value: min(Double(done) / Double(goal), 1)).tint(.books)
        }
    }

    private var currentlyReadingSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("CURRENTLY READING").sectionLabelStyle()
                Spacer()
                Button("Add session") { showAddSession = true }
                    .font(.rowDetail)
                    .foregroundStyle(Color.books)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(currentlyReading) { book in
                        CurrentReadCard(book: book) { timerBook = book }
                    }
                }
            }
        }
    }

    private func syncWidget() {
        BooksWidgetSync.update(books: books)
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "books.vertical").font(.system(size: 34)).foregroundStyle(Color.books)
            Text("No books yet").font(.rowTitle).foregroundStyle(Color.ink)
            Text("Search by title, author, or ISBN, scan a barcode, or add one by hand.")
                .font(.rowDetail).foregroundStyle(Color.inkSecondary).multilineTextAlignment(.center)
            Button("Add a book") { showAdd = true }
                .buttonStyle(.borderedProminent).tint(.booksFill)
            Button("Import from Goodreads") { showGoodreadsImporter = true }
                .font(.rowDetail).foregroundStyle(Color.books)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 70)
    }

    // MARK: - Library

    @ViewBuilder
    private var librarySection: some View {
        switch section {
        case .books: booksSection
        case .series: SeriesListView(books: books)
        case .authors: AuthorsListView(books: books)
        case .lists: BookListsView()
        }
    }

    private var booksSection: some View {
        VStack(spacing: 12) {
            HStack {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        BookFilterChip(title: "All", isOn: statusFilter == nil && !favoritesOnly) {
                            statusFilter = nil; favoritesOnly = false
                        }
                        BookFilterChip(title: "Favorites", systemImage: "heart.fill", isOn: favoritesOnly) { favoritesOnly.toggle() }
                        ForEach(ReadingStatus.allCases) { status in
                            BookFilterChip(title: status.displayName, systemImage: status.icon, isOn: statusFilter == status) {
                                statusFilter = statusFilter == status ? nil : status
                            }
                        }
                    }
                }
                Menu {
                    Picker("Sort by", selection: $sort) {
                        ForEach(BookSort.allCases) { Text($0.displayName).tag($0) }
                    }
                } label: { Image(systemName: "arrow.up.arrow.down").foregroundStyle(Color.books) }
                    .accessibilityLabel("Sort books")
            }
            if visibleBooks.isEmpty {
                ContentUnavailableView("No matching books", systemImage: "magnifyingglass",
                                       description: Text("Try a different search or filter."))
                    .padding(.top, 20)
            }
            LazyVStack(spacing: 10) {
                ForEach(visibleBooks) { book in
                    NavigationLink { BookDetailView(book: book) } label: { BookRow(book: book) }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(book.isFavorite ? "Remove from favorites" : "Add to favorites",
                                   systemImage: book.isFavorite ? "heart.slash" : "heart") {
                                book.isFavorite.toggle()
                                try? modelContext.save()
                            }
                            Button("Delete", systemImage: "trash", role: .destructive) { bookToDelete = book }
                        }
                }
            }
        }
    }
}

private struct CurrentReadCard: View {
    let book: Book
    let onTimer: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            NavigationLink { BookDetailView(book: book) } label: { BookCoverView(book: book, width: 64) }
                .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 6) {
                Text(book.title).font(.rowTitle).foregroundStyle(Color.ink).lineLimit(2)
                if book.pageCount > 0 {
                    Text("Page \(book.currentPage) of \(book.pageCount)").font(.rowDetail).foregroundStyle(Color.inkSecondary)
                    ProgressView(value: book.progressFraction).tint(.books)
                }
                Spacer(minLength: 2)
                HStack(spacing: 8) {
                    Button(action: onTimer) { Label("Timer", systemImage: "timer") }
                        .buttonStyle(.borderedProminent)
                        .tint(.booksFill)
                }
                .font(.rowDetail)
                .controlSize(.small)
            }
            .frame(width: 210, alignment: .leading)
        }
        .padding(12)
        .cardStyle(radius: 18)
    }
}
