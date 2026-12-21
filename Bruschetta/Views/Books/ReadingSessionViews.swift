import SwiftUI
import SwiftData

/// Saves a session against a book, keeping the current read's page in step. Starts a read first
/// if the book isn't being read yet, so every session belongs to a read.
@MainActor
func logReadingSession(book: Book, date: Date, minutes: Int, pages: Int, newPage: Int? = nil, in context: ModelContext) {
    let read = book.currentRead ?? book.startRead(on: date, in: context)
    let session = ReadingSession(date: date, pagesRead: pages, minutes: minutes)
    context.insert(session)
    session.book = book
    if let newPage {
        read.currentPage = max(0, book.pageCount > 0 ? min(newPage, book.pageCount) : newPage)
    } else if pages > 0 {
        let next = read.currentPage + pages
        read.currentPage = book.pageCount > 0 ? min(next, book.pageCount) : next
    }
    try? context.save()
}

/// Add a session by hand, including on a past day.
struct SessionEditorView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Book.title) private var books: [Book]

    @State private var selected: Book?
    @State private var date = Date()
    @State private var minutes = 20
    @State private var pages = 10

    init(book: Book? = nil) {
        _selected = State(initialValue: book)
    }

    private var candidates: [Book] {
        books.filter { $0.status != .finished || $0 === selected }
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker("Book", selection: $selected) {
                    Text("Choose a book").tag(Book?.none)
                    ForEach(candidates) { Text($0.title).tag(Optional($0)) }
                }
                DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)
                Stepper("\(minutes) minutes", value: $minutes, in: 0...600, step: 5)
                Stepper("\(pages) pages", value: $pages, in: 0...2000)
            }
            .navigationTitle("Add session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let selected {
                            logReadingSession(book: selected, date: date, minutes: minutes, pages: pages, in: modelContext)
                        }
                        dismiss()
                    }
                    .disabled(selected == nil)
                }
            }
        }
        .tint(.books)
    }
}

/// A reading timer. Elapsed time comes from timestamps, so it stays right while the app is
/// in the background or the screen is locked.
struct ReadTimerView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    let book: Book

    @State private var accumulated: TimeInterval = 0
    @State private var runStart: Date?
    @State private var finishing = false
    @State private var endPage = 0
    @State private var markFinished = false
    @State private var elapsedAtStop: TimeInterval = 0

    private func elapsed(at now: Date) -> TimeInterval {
        accumulated + (runStart.map { now.timeIntervalSince($0) } ?? 0)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 28) {
                BookCoverView(book: book, width: 90)
                    .padding(.top, 24)
                Text(book.title).font(.rowTitle).foregroundStyle(Color.ink).multilineTextAlignment(.center)

                if finishing {
                    finishForm
                } else {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(format(elapsed(at: context.date)))
                            .font(.system(size: 64, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(Color.ink)
                            .accessibilityLabel("Elapsed time \(format(elapsed(at: context.date)))")
                    }
                    controls
                }
                Spacer()
            }
            .padding(24)
            .background(Color.paper)
            .navigationTitle("Reading session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Discard") { dismiss() } }
            }
            .onAppear {
                endPage = book.currentPage
                runStart = Date()
                UIApplication.shared.isIdleTimerDisabled = true
            }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        }
        .tint(.books)
        .interactiveDismissDisabled(runStart != nil || accumulated > 0)
    }

    private var controls: some View {
        HStack(spacing: 14) {
            Button {
                if let start = runStart {
                    accumulated += Date().timeIntervalSince(start)
                    runStart = nil
                } else {
                    runStart = Date()
                }
            } label: {
                Label(runStart == nil ? "Resume" : "Pause", systemImage: runStart == nil ? "play.fill" : "pause.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            Button {
                elapsedAtStop = elapsed(at: Date())
                runStart = nil
                accumulated = elapsedAtStop
                finishing = true
            } label: {
                Label("Finish", systemImage: "stop.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.booksFill)
        }
        .controlSize(.large)
    }

    private var finishForm: some View {
        VStack(spacing: 18) {
            Text("\(max(1, Int((elapsedAtStop / 60).rounded()))) min").font(.cardNumeral).foregroundStyle(Color.ink)
            Stepper("Now on page \(endPage)", value: $endPage, in: 0...max(book.pageCount, 5000))
            Toggle("I finished this book", isOn: $markFinished)
            Button("Save session") { save() }
                .buttonStyle(.borderedProminent)
                .tint(.booksFill)
                .controlSize(.large)
        }
    }

    private func save() {
        let minutes = max(1, Int((elapsedAtStop / 60).rounded()))
        let pagesRead = max(0, endPage - book.currentPage)
        logReadingSession(book: book, date: Date(), minutes: minutes, pages: pagesRead, newPage: endPage, in: modelContext)
        if markFinished, let read = book.currentRead {
            read.setStatus(.finished, pageCount: book.pageCount)
            try? modelContext.save()
        }
        dismiss()
    }

    private func format(_ interval: TimeInterval) -> String {
        let total = Int(interval)
        let hours = total / 3600, minutes = (total % 3600) / 60, seconds = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, seconds)
            : String(format: "%02d:%02d", minutes, seconds)
    }
}
