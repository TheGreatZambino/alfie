import SwiftUI

/// Pick a month and share a picture of it: books finished, pages, time, and days read.
struct ReadingRecapView: View {
    @Environment(\.dismiss) private var dismiss
    let books: [Book]
    let sessions: [ReadingSession]

    @State private var month = Calendar.current.dateInterval(of: .month, for: Date())!.start
    @State private var image: Image?
    @State private var rendered: UIImage?

    private let calendar = Calendar.current

    private var data: RecapData {
        let finished = books.filter { book in
            book.finishedReads.contains { read in
                guard let finish = read.finishDate else { return false }
                return calendar.isDate(finish, equalTo: month, toGranularity: .month)
            }
        }
        let monthSessions = sessions.filter { calendar.isDate($0.date, equalTo: month, toGranularity: .month) }
        return RecapData(
            month: month,
            covers: finished.sorted { $0.title < $1.title },
            pages: monthSessions.reduce(0) { $0 + $1.pagesRead },
            minutes: monthSessions.reduce(0) { $0 + $1.minutes },
            daysRead: Set(monthSessions.map { calendar.startOfDay(for: $0.date) }).count
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    HStack {
                        Button { shift(-1) } label: { Image(systemName: "chevron.left") }.accessibilityLabel("Previous month")
                        Spacer()
                        Text(month.formatted(.dateTime.month(.wide).year())).font(.rowTitle)
                        Spacer()
                        Button { shift(1) } label: { Image(systemName: "chevron.right") }
                            .accessibilityLabel("Next month")
                            .disabled(calendar.isDate(month, equalTo: Date(), toGranularity: .month))
                    }
                    .foregroundStyle(Color.books)

                    RecapCard(data: data)
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .shadow(color: .black.opacity(0.15), radius: 12, y: 6)
                }
                .padding(20)
            }
            .background(Color.paper)
            .navigationTitle("Monthly recap")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    if let image {
                        ShareLink(item: image, preview: SharePreview("Reading recap", image: image))
                    }
                }
            }
            .task(id: month) { await render() }
        }
        .tint(.books)
    }

    private func shift(_ months: Int) {
        if let next = calendar.date(byAdding: .month, value: months, to: month) { month = next }
    }

    @MainActor
    private func render() async {
        let renderer = ImageRenderer(content: RecapCard(data: data).frame(width: 360, height: 480))
        renderer.scale = 3
        if let ui = renderer.uiImage {
            rendered = ui
            image = Image(uiImage: ui)
        }
    }
}

struct RecapData {
    let month: Date
    let covers: [Book]
    let pages: Int
    let minutes: Int
    let daysRead: Int
}

/// The shareable card. Drawn with plain views (no network images) so it renders to a picture reliably.
struct RecapCard: View {
    let data: RecapData

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 2) {
                Text("MY READING").font(.system(size: 12, weight: .semibold)).tracking(2).opacity(0.7)
                Text(data.month.formatted(.dateTime.month(.wide).year())).font(.system(size: 26, weight: .bold, design: .serif))
            }
            HStack(spacing: 0) {
                stat("\(data.covers.count)", data.covers.count == 1 ? "BOOK" : "BOOKS")
                stat(data.pages.formatted(), "PAGES")
                stat(hoursText, "READ")
                stat("\(data.daysRead)", data.daysRead == 1 ? "DAY" : "DAYS")
            }
            if data.covers.isEmpty {
                Spacer()
                Text("No books finished this month").font(.system(size: 14)).opacity(0.7)
                Spacer()
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: min(max(data.covers.count, 1), 4)), spacing: 8) {
                    ForEach(Array(data.covers.prefix(8).enumerated()), id: \.offset) { _, book in
                        BookCoverView(book: book, width: 70)
                            .frame(maxWidth: .infinity)
                    }
                }
                if data.covers.count > 8 {
                    Text("+\(data.covers.count - 8) more").font(.system(size: 12)).opacity(0.7)
                }
                Spacer(minLength: 0)
            }
            Text("Alfie Track").font(.system(size: 11, weight: .semibold)).tracking(1).opacity(0.6)
        }
        .foregroundStyle(.white)
        .padding(24)
        .frame(maxWidth: .infinity)
        .frame(height: 480)
        .background(LinearGradient(colors: [Color(hex: "#4A2C5A"), Color(hex: "#7A4E8C")], startPoint: .top, endPoint: .bottom))
    }

    private var hoursText: String {
        data.minutes >= 60 ? "\(data.minutes / 60)h \(data.minutes % 60)m" : "\(data.minutes)m"
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 20, weight: .bold, design: .rounded)).minimumScaleFactor(0.6).lineLimit(1)
            Text(label).font(.system(size: 9, weight: .semibold)).tracking(1).opacity(0.7)
        }
        .frame(maxWidth: .infinity)
    }
}
