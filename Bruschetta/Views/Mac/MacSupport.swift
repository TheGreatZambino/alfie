import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// Mac-only helpers. Compiled everywhere so call sites need no `#if`, but they do nothing
/// outside Mac Catalyst.
enum MacApp {
    static var isMac: Bool {
        #if targetEnvironment(macCatalyst)
        true
        #else
        false
        #endif
    }

    /// Posted by the File menu to jump to the Import screen.
    static let showImportNotification = Notification.Name("MacApp.showImport")

    /// Keeps the window from shrinking below a usable size.
    @MainActor
    static func configureWindows() {
        #if targetEnvironment(macCatalyst)
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            scene.sizeRestrictions?.minimumSize = CGSize(width: 960, height: 640)
        }
        #endif
    }
}

extension View {
    /// Phone layouts stretch badly across a wide Mac window: center them in a readable column.
    @ViewBuilder
    func macReadableWidth(_ maxWidth: CGFloat = 1000) -> some View {
        if MacApp.isMac {
            self.frame(maxWidth: maxWidth).frame(maxWidth: .infinity)
        } else {
            self
        }
    }
}

// MARK: - Import screen

/// One place on the Mac to bring data in from files. Goodreads first; more sources slot in as cards.
struct MacImportView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var books: [Book]

    @State private var showFileImporter = false
    @State private var isTargeted = false
    @State private var log: [LogEntry] = []

    struct LogEntry: Identifiable {
        let id = UUID()
        let date = Date()
        let source: String
        let message: String
        let isError: Bool
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("IMPORT").eyebrowStyle(color: .books)
                    Text("Bring in your data").font(.screenHeadline).foregroundStyle(Color.ink)
                    Text("Imports sync to your iPhone through iCloud.")
                        .font(.subheadline).foregroundStyle(Color.inkTertiary)
                }

                goodreadsCard

                if !log.isEmpty { logSection }
            }
            .padding(24)
        }
        .background(Color.paper)
        .fileImporter(isPresented: $showFileImporter,
                      allowedContentTypes: [.commaSeparatedText, .plainText],
                      allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): importGoodreads(urls)
            case .failure(let error): record("Goodreads", error.localizedDescription, isError: true)
            }
        }
    }

    private var goodreadsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("Goodreads library", systemImage: "books.vertical")
                    .font(.headline).foregroundStyle(Color.books)
                Spacer()
                Text("\(books.count) in app").font(.subheadline).foregroundStyle(Color.inkTertiary)
            }

            Text("On goodreads.com: My Books → Import and export → Export Library. Drop the CSV below. Books already in the app (same title and author) are skipped, so re-importing a newer export is safe.")
                .font(.subheadline).foregroundStyle(Color.inkSecondary)

            VStack(spacing: 10) {
                Image(systemName: "square.and.arrow.down").font(.system(size: 28))
                Text("Drop a Goodreads CSV here").font(.headline)
                Button("Choose File…") { showFileImporter = true }
                    .buttonStyle(.borderedProminent).tint(.books)
            }
            .foregroundStyle(isTargeted ? Color.books : Color.inkSecondary)
            .frame(maxWidth: .infinity, minHeight: 170)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(isTargeted ? Color.books : Color.inkTertiary.opacity(0.4),
                                  style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                    .background((isTargeted ? Color.books.opacity(0.08) : .clear).clipShape(RoundedRectangle(cornerRadius: 16)))
            )
            .dropDestination(for: URL.self) { urls, _ in
                importGoodreads(urls)
                return !urls.isEmpty
            } isTargeted: { isTargeted = $0 }
        }
        .padding(20)
        .background(Color.paper)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.inkTertiary.opacity(0.25)))
    }

    private var logSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Recent imports").font(.headline).foregroundStyle(Color.ink)
            ForEach(log) { entry in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: entry.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .foregroundStyle(entry.isError ? Color.red : Color.books)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.source).font(.subheadline.weight(.semibold))
                        Text(entry.message).font(.subheadline).foregroundStyle(Color.inkSecondary)
                    }
                    Spacer()
                    Text(entry.date, style: .time).font(.caption).foregroundStyle(Color.inkTertiary)
                }
            }
        }
    }

    private func importGoodreads(_ urls: [URL]) {
        for url in urls {
            do {
                let result = try GoodreadsImportService.importBooks(from: url, into: modelContext)
                try? modelContext.save()
                record(url.lastPathComponent, result.summary, isError: false)
            } catch {
                record(url.lastPathComponent, error.localizedDescription, isError: true)
            }
        }
    }

    private func record(_ source: String, _ message: String, isError: Bool) {
        log.insert(LogEntry(source: source, message: message, isError: isError), at: 0)
    }
}
