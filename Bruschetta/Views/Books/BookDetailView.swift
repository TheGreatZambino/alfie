import SwiftUI
import SwiftData

/// Details and editing for one book. Fields save as they change.
struct BookDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \BookList.name) private var allLists: [BookList]
    @Bindable var book: Book

    @State private var showDeleteConfirm = false
    @State private var showTimer = false
    @State private var showCoverPicker = false
    @State private var showAddSession = false
    @State private var seriesNumberText = ""
    @State private var pageCountText = ""
    @State private var yearText = ""
    @State private var audioHoursText = ""

    var body: some View {
        Form {
            headerSection
            readingSection
            historySection
            detailsSection
            Section("Notes") {
                TextField("Thoughts, quotes, reminders…", text: $book.notes, axis: .vertical)
                    .lineLimit(3...10)
            }
            if book.totalMinutesLogged > 0 || book.totalPagesLogged > 0 {
                Section("Logged") {
                    LabeledContent("Reading time", value: "\(book.totalMinutesLogged / 60)h \(book.totalMinutesLogged % 60)m")
                    LabeledContent("Pages", value: "\(book.totalPagesLogged)")
                }
            }
            Section {
                Button("Delete book", role: .destructive) { showDeleteConfirm = true }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.paper)
        .navigationTitle(book.title)
        .navigationBarTitleDisplayMode(.inline)
        .tint(.books)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareCardButton(tint: .books, shareTitle: book.title) { BookShareCard(book: book) }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    ForEach(allLists) { list in
                        let isIn = (list.books ?? []).contains { $0 === book }
                        Button(list.name, systemImage: isIn ? "checkmark" : "") { toggle(list, isIn: isIn) }
                    }
                    if allLists.isEmpty { Text("Create lists from the Lists tab") }
                } label: { Image(systemName: "text.badge.plus") }
                .accessibilityLabel("Add to list")
            }
        }
        .onAppear {
            pageCountText = book.pageCount > 0 ? String(book.pageCount) : ""
            yearText = book.publicationYear > 0 ? String(book.publicationYear) : ""
            audioHoursText = book.audioMinutes > 0 ? (Double(book.audioMinutes) / 60).formatted(.number.precision(.fractionLength(0...1))) : ""
            seriesNumberText = book.seriesNumber.map { $0.formatted(.number.precision(.fractionLength(0...1))) } ?? ""
        }
        .onDisappear { try? modelContext.save() }
        .sheet(isPresented: $showAddSession) { SessionEditorView(book: book) }
        .sheet(isPresented: $showCoverPicker) { CoverPickerView(book: book) }
        .fullScreenCover(isPresented: $showTimer) { ReadTimerView(book: book) }
        .confirmationDialog("Delete this book?", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                modelContext.delete(book)
                try? modelContext.save()
                dismiss()
            }
        } message: {
            Text("This removes the book and its reading history from Alfie Track.")
        }
    }

    // MARK: - Sections

    private var headerSection: some View {
        Section {
            HStack(alignment: .top, spacing: 16) {
                BookCoverView(book: book, width: 90)
                    .onTapGesture { if !book.openLibraryKey.isEmpty { showCoverPicker = true } }
                VStack(alignment: .leading, spacing: 6) {
                    TextField("Title", text: $book.title, axis: .vertical)
                        .font(.system(size: 20, weight: .bold))
                    TextField("Author", text: $book.author)
                        .foregroundStyle(Color.inkSecondary)
                    if !book.genres.isEmpty {
                        Text(book.genres.prefix(4).joined(separator: " · "))
                            .font(.rowDetail).foregroundStyle(Color.inkTertiary)
                    }
                    if !book.openLibraryKey.isEmpty {
                        Button("Change cover", systemImage: "photo") { showCoverPicker = true }
                            .font(.rowDetail)
                            .buttonStyle(.borderless)
                    }
                    Button {
                        book.isFavorite.toggle()
                    } label: {
                        Label(book.isFavorite ? "Favorite" : "Add to favorites", systemImage: book.isFavorite ? "heart.fill" : "heart")
                            .font(.rowDetail)
                    }
                    .buttonStyle(.borderless)
                }
            }
        }
    }

    @ViewBuilder
    private var readingSection: some View {
        Section("Reading") {
            if let read = book.currentRead {
                Stepper("Page \(read.currentPage)\(book.pageCount > 0 ? " of \(book.pageCount)" : "")",
                        value: Bindable(read).currentPage, in: 0...max(book.pageCount, 10_000))
                Button("Start timer", systemImage: "timer") { showTimer = true }
                Button("Add session", systemImage: "plus.circle") { showAddSession = true }
                Button("Mark finished", systemImage: "checkmark.circle") {
                    read.setStatus(.finished, pageCount: book.pageCount)
                    try? modelContext.save()
                }
                Button("Stop reading", systemImage: "pause.circle") {
                    read.setStatus(.stopped, pageCount: book.pageCount)
                    try? modelContext.save()
                }
            } else {
                Menu("Start reading", systemImage: "book") {
                    ForEach(BookFormat.allCases) { format in
                        Button(format.displayName, systemImage: format.icon) {
                            book.startRead(format: format, in: modelContext)
                            try? modelContext.save()
                        }
                    }
                }
                Button("Mark as finished", systemImage: "checkmark.circle") {
                    book.startRead(status: .finished, in: modelContext)
                    try? modelContext.save()
                }
                Toggle("Want to read", isOn: $book.onWantToRead)
            }
        }
    }

    private var historySection: some View {
        Section("Reading history") {
            if book.sortedReads.isEmpty {
                Text("No reads yet.").font(.rowDetail).foregroundStyle(Color.inkSecondary)
            }
            ForEach(book.sortedReads) { read in
                NavigationLink { ReadEditorView(read: read, book: book) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(read.dateRangeText).font(.rowTitle)
                        HStack(spacing: 8) {
                            Label(read.format.displayName, systemImage: read.format.icon)
                            Text(read.status.displayName)
                            if read.halfStarRating > 0 {
                                Label((Double(read.halfStarRating) / 2).formatted(.number.precision(.fractionLength(0...1))), systemImage: "star.fill")
                            }
                        }
                        .font(.rowDetail).foregroundStyle(Color.inkSecondary)
                    }
                }
            }
            if book.currentRead == nil, !book.sortedReads.isEmpty {
                Button("Read again", systemImage: "arrow.counterclockwise") {
                    book.startRead(in: modelContext)
                    try? modelContext.save()
                }
            }
            Button("Add a past read", systemImage: "calendar.badge.plus") {
                let read = book.startRead(status: .finished, in: modelContext)
                read.startDate = nil
                read.finishDate = nil
                try? modelContext.save()
            }
        }
    }

    private var detailsSection: some View {
        Section("Details") {
            TextField("Series", text: $book.seriesName)
            if !book.seriesName.isEmpty {
                TextField("Number in series", text: $seriesNumberText)
                    .keyboardType(.decimalPad)
                    .onChange(of: seriesNumberText) { _, text in
                        book.seriesNumber = Double(text.replacingOccurrences(of: ",", with: "."))
                    }
            }
            TextField("Pages", text: $pageCountText)
                .keyboardType(.numberPad)
                .onChange(of: pageCountText) { _, text in book.pageCount = Int(text) ?? 0 }
            TextField("Audiobook length (hours)", text: $audioHoursText)
                .keyboardType(.decimalPad)
                .onChange(of: audioHoursText) { _, text in
                    book.audioMinutes = Int(((Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0) * 60).rounded())
                }
            TextField("Year published", text: $yearText)
                .keyboardType(.numberPad)
                .onChange(of: yearText) { _, text in book.publicationYear = Int(text) ?? 0 }
            TextField("Genres (comma-separated)", text: $book.subjectsText)
            TextField("Recommended by", text: $book.recommendedBy)
        }
    }

    private func toggle(_ list: BookList, isIn: Bool) {
        if isIn {
            list.books?.removeAll { $0 === book }
        } else {
            list.books = (list.books ?? []) + [book]
        }
        try? modelContext.save()
    }
}

/// Edit one read: its status, format, rating, dates and page.
struct ReadEditorView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Bindable var read: BookRead
    let book: Book

    var body: some View {
        Form {
            Section {
                Picker("Status", selection: Binding(get: { read.status }, set: { read.setStatus($0, pageCount: book.pageCount) })) {
                    ForEach(ReadingStatus.readStates) { Text($0.displayName).tag($0) }
                }
                Picker("Format", selection: Binding(get: { read.format }, set: { read.format = $0 })) {
                    ForEach(BookFormat.allCases) { Label($0.displayName, systemImage: $0.icon).tag($0) }
                }
                HStack {
                    Text("Rating")
                    Spacer()
                    StarRatingView(halfStars: $read.halfStarRating, size: 22)
                }
                if read.status != .finished {
                    Stepper("Page \(read.currentPage)", value: $read.currentPage, in: 0...max(book.pageCount, 10_000))
                }
            }
            Section("Dates") {
                OptionalDateRow(label: "Started", date: $read.startDate)
                OptionalDateRow(label: "Finished", date: $read.finishDate)
                if read.finishDate != nil {
                    Picker("Finish date is known to the", selection: Binding(get: { read.finishPrecision }, set: { read.finishPrecision = $0 })) {
                        ForEach(DatePrecision.allCases) { Text($0.displayName).tag($0) }
                    }
                }
            }
            Section {
                Button("Delete this read", role: .destructive) {
                    modelContext.delete(read)
                    try? modelContext.save()
                    dismiss()
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.paper)
        .navigationTitle(read.dateRangeText)
        .navigationBarTitleDisplayMode(.inline)
        .tint(.books)
        .onDisappear { try? modelContext.save() }
    }
}
