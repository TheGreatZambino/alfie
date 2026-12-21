import SwiftUI
import SwiftData

enum LibrarySection: String, CaseIterable, Identifiable {
    case books, series, authors, lists
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

/// The Books tab: today's reading, what's in progress, and the library.
struct BooksView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var books: [Book]
    @Query private var sessions: [ReadingSession]
    @AppStorage("bookSort") private var sort: BookSort = .dateAdded
    @AppStorage("bookDailyGoalMinutes") private var dailyGoalMinutes = 0
    @State private var section: LibrarySection = .books
    @State private var search = ""
    @State private var statusFilter: ReadingStatus?
    @State private var favoritesOnly = false
    @State private var showAdd = false
    @State private var showSettings = false
    @State private var showAddSession = false
    @State private var timerBook: Book?
    @State private var bookToDelete: Book?

    private var visibleBooks: [Book] {
        Book.filtered(books, search: search, status: statusFilter, favoritesOnly: favoritesOnly, sort: sort)
    }

    private var currentlyReading: [Book] {
        books.filter { $0.status == .reading }.sorted { ($0.currentRead?.sortDate ?? .distantPast) > ($1.currentRead?.sortDate ?? .distantPast) }
    }

    private var readingDays: Set<Date> { ReadingStats.readingDays(sessions.map(\.date)) }
    private var minutesToday: Int {
        sessions.filter { Calendar.current.isDateInToday($0.date) }.reduce(0) { $0 + $1.minutes }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    header
                    if books.isEmpty {
                        emptyState
                    } else {
                        todayCard
                        if !currentlyReading.isEmpty { currentlyReadingSection }
                        Picker("Library", selection: $section) {
                            ForEach(LibrarySection.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        librarySection
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 90)
            }
            .background(Color.paper)
            .toolbar(.hidden, for: .navigationBar)
            .searchable(text: $search, prompt: "Search your library")
            .onAppear { syncWidget() }
            .onChange(of: sessions.count) { _, _ in syncWidget() }
            .onChange(of: books.map(\.status)) { _, _ in syncWidget() }
            .onChange(of: dailyGoalMinutes) { _, _ in syncWidget() }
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
            Button { showAdd = true } label: { Image(systemName: "plus").frame(width: 36, height: 36) }
                .accessibilityLabel("Add book")
            Button { showSettings = true } label: { Image(systemName: "gearshape").frame(width: 36, height: 36) }
                .accessibilityLabel("Settings")
        }
        .foregroundStyle(Color.books)
    }

    private var todayCard: some View {
        let streak = ReadingStats.currentStreak(days: readingDays)
        let progress = ReadingStats.goalProgress(minutesToday: minutesToday, goalMinutes: dailyGoalMinutes)
        return HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Image(systemName: "flame.fill").foregroundStyle(streak > 0 ? Color.books : Color.inkQuaternary)
                    Text("\(streak)").font(.cardNumeral).foregroundStyle(Color.ink)
                }
                Text(streak == 1 ? "day streak" : "day streak").font(.rowDetail).foregroundStyle(Color.inkSecondary)
            }
            Divider().frame(height: 36)
            VStack(alignment: .leading, spacing: 6) {
                Text(dailyGoalMinutes > 0 ? "\(minutesToday) of \(dailyGoalMinutes) min today" : "\(minutesToday) min today")
                    .font(.rowTitle).foregroundStyle(Color.ink)
                if dailyGoalMinutes > 0 { ProgressView(value: progress).tint(.books) }
            }
            Spacer(minLength: 0)
            Menu {
                Button("No daily goal") { dailyGoalMinutes = 0 }
                ForEach([10, 15, 20, 30, 45, 60], id: \.self) { minutes in
                    Button("\(minutes) minutes a day") { dailyGoalMinutes = minutes }
                }
            } label: {
                Image(systemName: "target").frame(width: 32, height: 32).foregroundStyle(Color.books)
            }
            .accessibilityLabel("Daily reading goal")
        }
        .padding(16)
        .cardStyle(radius: 20)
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
                        CurrentReadCard(book: book, readToday: readToday(book)) {
                            logReadingSession(book: book, date: Date(), minutes: 0, pages: 0, in: modelContext)
                        } onTimer: { timerBook = book }
                    }
                }
            }
        }
    }

    private func syncWidget() {
        BooksWidgetSync.update(books: books, sessions: sessions)
    }

    private func readToday(_ book: Book) -> Bool {
        (book.sessions ?? []).contains { Calendar.current.isDateInToday($0.date) }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "books.vertical").font(.system(size: 34)).foregroundStyle(Color.books)
            Text("No books yet").font(.rowTitle).foregroundStyle(Color.ink)
            Text("Search by title, author, or ISBN, scan a barcode, or add one by hand.")
                .font(.rowDetail).foregroundStyle(Color.inkSecondary).multilineTextAlignment(.center)
            Button("Add a book") { showAdd = true }
                .buttonStyle(.borderedProminent).tint(.booksFill)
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
    let readToday: Bool
    let onLogToday: () -> Void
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
                    Button(action: onLogToday) {
                        Label(readToday ? "Read today" : "I read today", systemImage: readToday ? "checkmark.circle.fill" : "checkmark.circle")
                    }
                    .buttonStyle(.bordered)
                    .disabled(readToday)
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
