import SwiftUI
import SwiftData

/// Lets the user swap a book's cover for one from another edition of the same work.
struct CoverPickerView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    let book: Book

    @State private var coverIDs: [Int] = []
    @State private var isLoading = true
    @State private var failed = false
    @State private var savingID: Int?

    private let columns = [GridItem(.adaptive(minimum: 90), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                if isLoading {
                    ProgressView().padding(.top, 60)
                } else if failed {
                    ContentUnavailableView("Couldn't load covers", systemImage: "wifi.exclamationmark",
                                           description: Text("Check your connection and try again."))
                } else if coverIDs.isEmpty {
                    ContentUnavailableView("No other covers", systemImage: "photo",
                                           description: Text("Open Library has no other covers for this book."))
                } else {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(coverIDs, id: \.self) { id in
                            Button { Task { await choose(id) } } label: {
                                AsyncImage(url: OpenLibraryService.coverURL(coverID: id, size: .medium)) { image in
                                    image.resizable().scaledToFill()
                                } placeholder: {
                                    Color.booksTint
                                }
                                .frame(height: 135)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .overlay {
                                    if savingID == id { ProgressView().padding().background(.regularMaterial, in: Circle()) }
                                    else if book.coverID == id {
                                        RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.books, lineWidth: 3)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .disabled(savingID != nil)
                            .accessibilityLabel("Cover \(id)")
                        }
                    }
                    .padding(20)
                }
            }
            .background(Color.paper)
            .navigationTitle("Choose a cover")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .task { await load() }
        }
    }

    private func load() async {
        do {
            var ids = try await OpenLibraryService.shared.alternateCoverIDs(workKey: book.openLibraryKey)
            if book.coverID > 0, !ids.contains(book.coverID) { ids.insert(book.coverID, at: 0) }
            coverIDs = ids
        } catch {
            failed = true
        }
        isLoading = false
    }

    private func choose(_ id: Int) async {
        savingID = id
        if let data = await OpenLibraryService.shared.downloadCover(coverID: id) {
            book.coverData = data
            book.coverID = id
            try? modelContext.save()
            dismiss()
        }
        savingID = nil
    }
}
