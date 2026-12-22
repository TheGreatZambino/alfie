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

/// One place on the Mac to bring data in from files. Each source is a card; more slot in the same way.
struct MacImportView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var books: [Book]
    @Query private var bills: [Bill]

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

                ImportCard(
                    title: "Goodreads library",
                    icon: "books.vertical",
                    tint: .books,
                    countText: "\(books.count) in app",
                    instructions: "On goodreads.com: My Books → Import and export → Export Library. Drop the CSV below. Books already in the app (same title and author) are skipped, so re-importing a newer export is safe.",
                    dropPrompt: "Drop a Goodreads CSV here",
                    template: nil
                ) { url in
                    try GoodreadsImportService.importBooks(from: url, into: modelContext).summary
                } onResult: { record($0, $1, $2) }

                ImportCard(
                    title: "Bills",
                    icon: "calendar.badge.clock",
                    tint: .money,
                    countText: "\(bills.count) in app",
                    instructions: "Fill in the CSV template with your recurring bills, then drop it below. Use Get CSV Template for the expected columns.",
                    dropPrompt: "Drop a bills CSV here",
                    template: { BillImportService.writeTemplate() }
                ) { url in
                    try BillImportService.importBills(from: url, into: modelContext).summary
                } onResult: { record($0, $1, $2) }

                if !log.isEmpty { logSection }
            }
            .padding(24)
        }
        .background(Color.paper)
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

    private func record(_ source: String, _ message: String, _ isError: Bool) {
        log.insert(LogEntry(source: source, message: message, isError: isError), at: 0)
    }
}

/// A drop zone + file picker for one CSV source. `performImport` returns the summary text.
private struct ImportCard: View {
    @Environment(\.modelContext) private var modelContext

    let title: String
    let icon: String
    let tint: Color
    let countText: String
    let instructions: String
    let dropPrompt: String
    let template: (() -> URL?)?
    let performImport: (URL) throws -> String
    let onResult: (_ source: String, _ message: String, _ isError: Bool) -> Void

    @State private var showFileImporter = false
    @State private var isTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label(title, systemImage: icon).font(.headline).foregroundStyle(tint)
                Spacer()
                Text(countText).font(.subheadline).foregroundStyle(Color.inkTertiary)
            }

            Text(instructions).font(.subheadline).foregroundStyle(Color.inkSecondary)

            VStack(spacing: 10) {
                Image(systemName: "square.and.arrow.down").font(.system(size: 28))
                Text(dropPrompt).font(.headline)
                HStack {
                    Button("Choose File…") { showFileImporter = true }
                        .buttonStyle(.borderedProminent).tint(tint)
                    if let template {
                        Button("Get CSV Template") {
                            if let url = template() {
                                ActivityShareSheet.present(items: [url])
                            } else {
                                onResult(title, "The template couldn't be created.", true)
                            }
                        }
                        .buttonStyle(.bordered).tint(tint)
                    }
                }
            }
            .foregroundStyle(isTargeted ? tint : Color.inkSecondary)
            .frame(maxWidth: .infinity, minHeight: 170)
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(isTargeted ? tint : Color.inkTertiary.opacity(0.4),
                                  style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                    .background((isTargeted ? tint.opacity(0.08) : .clear).clipShape(RoundedRectangle(cornerRadius: 16)))
            )
            .dropDestination(for: URL.self) { urls, _ in
                run(urls)
                return !urls.isEmpty
            } isTargeted: { isTargeted = $0 }
        }
        .padding(20)
        .background(Color.paper)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.inkTertiary.opacity(0.25)))
        .fileImporter(isPresented: $showFileImporter,
                      allowedContentTypes: [.commaSeparatedText, .plainText],
                      allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): run(urls)
            case .failure(let error): onResult(title, error.localizedDescription, true)
            }
        }
    }

    private func run(_ urls: [URL]) {
        for url in urls {
            do {
                let summary = try performImport(url)
                try? modelContext.save()
                onResult(url.lastPathComponent, summary, false)
            } catch {
                onResult(url.lastPathComponent, error.localizedDescription, true)
            }
        }
    }
}
