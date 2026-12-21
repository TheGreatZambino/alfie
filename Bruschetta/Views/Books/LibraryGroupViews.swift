import SwiftUI
import SwiftData

/// Shows the books in a group (a series, an author, a list) as library rows.
struct BookCollectionView: View {
    let title: String
    let books: [Book]

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(books) { book in
                    NavigationLink { BookDetailView(book: book) } label: { BookRow(book: book) }
                        .buttonStyle(.plain)
                }
            }
            .padding(20)
        }
        .background(Color.paper)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct GroupRow: View {
    let title: String
    let detail: String
    let covers: [Book]

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                ForEach(Array(covers.prefix(3).enumerated()), id: \.offset) { index, book in
                    BookCoverView(book: book, width: 38)
                        .offset(x: CGFloat(index) * 10)
                }
            }
            .frame(width: 70, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.rowTitle).foregroundStyle(Color.ink).lineLimit(2)
                Text(detail).font(.rowDetail).foregroundStyle(Color.inkSecondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.inkQuaternary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(radius: 18)
        .accessibilityElement(children: .combine)
    }
}

struct SeriesListView: View {
    let books: [Book]

    private var groups: [(name: String, books: [Book])] {
        Dictionary(grouping: books.filter { !$0.seriesName.isEmpty }, by: \.seriesName)
            .map { (name: $0.key, books: $0.value.sorted { ($0.seriesNumber ?? .infinity) < ($1.seriesNumber ?? .infinity) }) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        if groups.isEmpty {
            ContentUnavailableView("No series yet", systemImage: "square.stack",
                                   description: Text("Add a series name to a book and it will be grouped here."))
        } else {
            LazyVStack(spacing: 10) {
                ForEach(groups, id: \.name) { group in
                    let finished = group.books.filter { $0.status == .finished }.count
                    NavigationLink { BookCollectionView(title: group.name, books: group.books) } label: {
                        GroupRowLabel(title: group.name,
                                      detail: "\(finished) of \(group.books.count) read · \(group.books.first?.author ?? "")",
                                      covers: group.books)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct AuthorsListView: View {
    let books: [Book]

    private var groups: [(name: String, books: [Book])] {
        Dictionary(grouping: books.filter { !$0.author.isEmpty }, by: \.author)
            .map { (name: $0.key, books: $0.value.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        if groups.isEmpty {
            ContentUnavailableView("No authors yet", systemImage: "person.2", description: Text("Authors appear here as you add books."))
        } else {
            LazyVStack(spacing: 10) {
                ForEach(groups, id: \.name) { group in
                    NavigationLink { BookCollectionView(title: group.name, books: group.books) } label: {
                        GroupRowLabel(title: group.name,
                                      detail: "\(group.books.count) \(group.books.count == 1 ? "book" : "books")",
                                      covers: group.books)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// Wrapper so the private row can be used from both lists above.
struct GroupRowLabel: View {
    let title: String
    let detail: String
    let covers: [Book]
    var body: some View { GroupRow(title: title, detail: detail, covers: covers) }
}

struct BookListsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \BookList.createdAt) private var lists: [BookList]
    @State private var showNew = false
    @State private var newName = ""

    var body: some View {
        VStack(spacing: 10) {
            ForEach(lists) { list in
                NavigationLink { BookListDetailView(list: list) } label: {
                    GroupRowLabel(title: list.name,
                                  detail: "\((list.books ?? []).count) \((list.books ?? []).count == 1 ? "book" : "books")",
                                  covers: list.books ?? [])
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button("Delete list", systemImage: "trash", role: .destructive) {
                        modelContext.delete(list)
                        try? modelContext.save()
                    }
                }
            }
            Button { newName = ""; showNew = true } label: {
                Label("Create list", systemImage: "plus").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(.books)
        }
        .alert("New list", isPresented: $showNew) {
            TextField("Name", text: $newName)
            Button("Create") {
                let name = newName.trimmingCharacters(in: .whitespaces)
                if !name.isEmpty {
                    modelContext.insert(BookList(name: name))
                    try? modelContext.save()
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

struct BookListDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var list: BookList
    @State private var showPicker = false

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                if (list.books ?? []).isEmpty {
                    ContentUnavailableView("Empty list", systemImage: "list.bullet", description: Text("Add books with the + button."))
                }
                ForEach(list.books ?? []) { book in
                    NavigationLink { BookDetailView(book: book) } label: { BookRow(book: book) }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Remove from list", systemImage: "minus.circle") {
                                list.books?.removeAll { $0 === book }
                                try? modelContext.save()
                            }
                        }
                }
            }
            .padding(20)
        }
        .background(Color.paper)
        .navigationTitle(list.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Add books", systemImage: "plus") { showPicker = true } }
        .sheet(isPresented: $showPicker) { BookPickerView(list: list) }
    }
}

private struct BookPickerView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Book.title) private var books: [Book]
    let list: BookList

    var body: some View {
        NavigationStack {
            List(books) { book in
                let isIn = (list.books ?? []).contains { $0 === book }
                Button {
                    if isIn { list.books?.removeAll { $0 === book } } else { list.books = (list.books ?? []) + [book] }
                    try? modelContext.save()
                } label: {
                    HStack {
                        Text(book.title).foregroundStyle(Color.ink)
                        Spacer()
                        if isIn { Image(systemName: "checkmark").foregroundStyle(Color.books) }
                    }
                }
            }
            .navigationTitle("Add books")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}
