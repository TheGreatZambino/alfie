import SwiftUI

/// A month of reading: covers on the days books were finished, tinted days where you read.
struct ReadingCalendarCard: View {
    let books: [Book]
    let sessions: [ReadingSession]
    let onAddSession: () -> Void

    @State private var month = Calendar.current.dateInterval(of: .month, for: Date())!.start
    private let calendar = Calendar.current

    private var days: [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: month) else { return [] }
        let count = calendar.dateComponents([.day], from: interval.start, to: interval.end).day ?? 0
        let weekday = calendar.component(.weekday, from: interval.start)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        return Array(repeating: nil, count: leading) + (0..<count).compactMap { calendar.date(byAdding: .day, value: $0, to: interval.start) }
    }

    private var monthSessions: [ReadingSession] {
        sessions.filter { calendar.isDate($0.date, equalTo: month, toGranularity: .month) }
    }

    private var finishedThisMonth: [Book] {
        books.filter { book in
            book.finishedReads.contains { read in
                guard let finish = read.finishDate, read.finishPrecision == .day else { return false }
                return calendar.isDate(finish, equalTo: month, toGranularity: .month)
            }
        }
    }

    private var daysElapsed: Int {
        calendar.isDate(month, equalTo: Date(), toGranularity: .month)
            ? calendar.component(.day, from: Date())
            : (calendar.range(of: .day, in: .month, for: month)?.count ?? 30)
    }

    var body: some View {
        let pages = monthSessions.reduce(0) { $0 + $1.pagesRead }
        VStack(spacing: 14) {
            HStack {
                Button { shift(-1) } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel("Previous month")
                Spacer()
                Text(month.formatted(.dateTime.month(.wide).year())).font(.rowTitle).foregroundStyle(Color.ink)
                Spacer()
                Button { shift(1) } label: { Image(systemName: "chevron.right") }
                    .accessibilityLabel("Next month")
                    .disabled(calendar.isDate(month, equalTo: Date(), toGranularity: .month))
            }
            .foregroundStyle(Color.books)

            HStack {
                statTile("\(finishedThisMonth.count)", "BOOKS")
                statTile(pages.formatted(), "PAGES")
                statTile((pages / max(daysElapsed, 1)).formatted(), "PAGES/DAY")
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                ForEach(weekdaySymbols, id: \.self) { symbol in
                    Text(symbol).font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.inkTertiary)
                }
                ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                    if let day { cell(for: day) } else { Color.clear.frame(height: 50) }
                }
            }

            Button(action: onAddSession) {
                Label("Add session", systemImage: "plus").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(.books)
        }
        .padding(16)
        .cardStyle(radius: 20)
    }

    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let start = calendar.firstWeekday - 1
        return Array(symbols[start...] + symbols[..<start])
    }

    private func statTile(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.cardNumeral).foregroundStyle(Color.ink)
            Text(label).font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.inkTertiary).tracking(0.6)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func cell(for day: Date) -> some View {
        let number = calendar.component(.day, from: day)
        let finished = books.first { book in
            book.finishedReads.contains { read in
                guard let finish = read.finishDate, read.finishPrecision == .day else { return false }
                return calendar.isDate(finish, inSameDayAs: day)
            }
        }
        let didRead = sessions.contains { calendar.isDate($0.date, inSameDayAs: day) }
        ZStack(alignment: .topLeading) {
            if let finished {
                BookCoverView(book: finished, width: 34)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            } else {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(didRead ? Color.books.opacity(0.35) : Color.fill)
            }
            Text("\(number)")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(finished != nil ? Color.white : (didRead ? Color.ink : Color.inkTertiary))
                .shadow(color: finished != nil ? .black.opacity(0.7) : .clear, radius: 2)
                .padding(4)
        }
        .frame(height: 50)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(day.formatted(.dateTime.month().day())): \(finished.map { "finished \($0.title)" } ?? (didRead ? "read" : "no reading"))")
    }

    private func shift(_ months: Int) {
        if let next = calendar.date(byAdding: .month, value: months, to: month) { month = next }
    }
}
