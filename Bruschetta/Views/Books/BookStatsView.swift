import SwiftUI
import SwiftData
import Charts

/// Reading stats for a chosen year: goals, ratings, pages, genres, authors, finish speed,
/// publication decades, formats, series progress, and a monthly calendar.
struct BookStatsView: View {
    @Query private var books: [Book]
    @Query private var sessions: [ReadingSession]
    @AppStorage(BookGoalKeys.yearly) private var yearlyGoal = 0
    @AppStorage(BookGoalKeys.monthly) private var monthlyGoal = 0
    @State private var year = Calendar.current.component(.year, from: Date())
    @State private var showGoals = false
    @State private var showRecap = false
    @State private var showAddSession = false

    private var allRecords: [ReadRecord] { books.flatMap(\.readRecords) }
    private var yearReads: [ReadRecord] { BookStats.finished(allRecords, in: year) }

    private var years: [Int] {
        let current = Calendar.current.component(.year, from: Date())
        let finishedYears = allRecords.compactMap { $0.finish.map { Calendar.current.component(.year, from: $0) } }
        return Array(Set(finishedYears + [current])).sorted(by: >)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                goalCard
                ReadingCalendarCard(books: books, sessions: sessions) { showAddSession = true }
                Button { showRecap = true } label: {
                    Label("Share a monthly recap", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.booksFill)
                .controlSize(.large)

                if yearReads.isEmpty {
                    ContentUnavailableView("Nothing finished in \(String(year))", systemImage: "chart.bar",
                                           description: Text("Finish a book and its stats show up here."))
                } else {
                    ratingsCard
                    pagesCard
                    genresCard
                    authorsCard
                    speedCard
                    decadesCard
                    formatsCard
                }
                seriesCard
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .background(Color.paper)
        .navigationTitle("Stats")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showGoals) { BookGoalsView() }
        .sheet(isPresented: $showRecap) { ReadingRecapView(books: books, sessions: sessions) }
        .sheet(isPresented: $showAddSession) { SessionEditorView() }
    }

    private var header: some View {
        HStack {
            Menu {
                Picker("Year", selection: $year) {
                    ForEach(years, id: \.self) { Text(String($0)).tag($0) }
                }
            } label: {
                Label(String(year), systemImage: "calendar").font(.rowTitle)
            }
            Spacer()
            Button("Goals", systemImage: "target") { showGoals = true }.font(.rowDetail)
        }
        .foregroundStyle(Color.books)
    }

    // MARK: - Cards

    private func card<Content: View>(_ title: String, _ subtitle: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 17, weight: .bold)).foregroundStyle(Color.ink)
                Text(subtitle ?? String(year)).font(.rowDetail).foregroundStyle(Color.inkSecondary)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .cardStyle(radius: 20)
    }

    private func bigNumber(_ value: String, _ unit: String) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 6) {
            Text(value).font(.heroNumeralCard).foregroundStyle(Color.ink)
            Text(unit).font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.inkTertiary).tracking(0.5)
        }
    }

    private var goalCard: some View {
        let now = Date()
        let isCurrentYear = year == Calendar.current.component(.year, from: now)
        let yearDone = yearReads.count
        let monthDone = BookStats.monthlyCounts(allRecords, year: year)[Calendar.current.component(.month, from: now) - 1]
        return card("Goals", "Books finished") {
            if yearlyGoal == 0 && monthlyGoal == 0 {
                Text("Set a yearly or monthly goal to track your pace.").font(.rowDetail).foregroundStyle(Color.inkSecondary)
                Button("Set a goal") { showGoals = true }.buttonStyle(.bordered).tint(.books)
            }
            if yearlyGoal > 0 {
                goalRow(label: "\(String(year)) goal", done: yearDone, goal: yearlyGoal,
                        pace: isCurrentYear ? BookStats.pace(done: yearDone, goal: yearlyGoal, fractionElapsed: BookStats.yearFraction(of: now)) : nil)
            }
            if monthlyGoal > 0, isCurrentYear {
                goalRow(label: "This month", done: monthDone, goal: monthlyGoal,
                        pace: BookStats.pace(done: monthDone, goal: monthlyGoal, fractionElapsed: BookStats.monthFraction(of: now)))
            }
        }
    }

    private func goalRow(label: String, done: Int, goal: Int, pace: BookStats.Pace?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label).font(.rowTitle).foregroundStyle(Color.ink)
                Spacer()
                Text("\(done) of \(goal)").font(.rowDetail).foregroundStyle(Color.inkSecondary)
            }
            ProgressView(value: min(Double(done) / Double(goal), 1)).tint(.books)
            if let pace {
                Text(paceText(pace)).font(.rowDetail).foregroundStyle(Color.inkTertiary)
            }
        }
    }

    private func paceText(_ pace: BookStats.Pace) -> String {
        switch pace {
        case .noGoal: return ""
        case .done: return "Goal reached."
        case .ahead(let n): return "\(n) \(n == 1 ? "book" : "books") ahead of pace."
        case .onPace: return "Right on pace."
        case .behind(let n): return "\(n) \(n == 1 ? "book" : "books") behind pace."
        }
    }

    private var ratingsCard: some View {
        let summary = BookStats.ratings(yearReads)
        return card("Ratings") {
            if let average = summary.average {
                bigNumber(average.formatted(.number.precision(.fractionLength(1))), "AVERAGE")
                Text("You rated \(summary.ratedCount) of \(summary.totalCount) \(summary.totalCount == 1 ? "book" : "books").")
                    .font(.rowDetail).foregroundStyle(Color.inkSecondary)
                Chart(Array(summary.histogram.enumerated()), id: \.offset) { index, count in
                    BarMark(x: .value("Stars", Double(index + 1) / 2), y: .value("Books", count), width: .fixed(14))
                        .foregroundStyle(Color.books)
                }
                .chartXScale(domain: 0...5.5)
                .chartXAxis { AxisMarks(values: [1, 2, 3, 4, 5]) { AxisValueLabel() } }
                .chartYAxis(.hidden)
                .frame(height: 110)
            } else {
                Text("Rate a book to see this.").font(.rowDetail).foregroundStyle(Color.inkSecondary)
            }
        }
    }

    private var pagesCard: some View {
        let pages = BookStats.monthlyPages(allRecords, year: year)
        let counts = BookStats.monthlyCounts(allRecords, year: year)
        let labels = Calendar.current.veryShortMonthSymbols
        return card("Pages", "\(String(year)) · pages of books finished") {
            bigNumber(pages.reduce(0, +).formatted(), "PAGES")
            Chart(0..<12, id: \.self) { month in
                BarMark(x: .value("Month", labels[month] + String(month)), y: .value("Pages", pages[month]))
                    .foregroundStyle(Color.books)
            }
            .chartXAxis {
                AxisMarks { value in
                    AxisValueLabel { if let id = value.as(String.self) { Text(String(id.prefix(1))) } }
                }
            }
            .chartYAxis(.hidden)
            .frame(height: 120)
            Text("\(counts.reduce(0, +)) \(counts.reduce(0, +) == 1 ? "book" : "books") finished")
                .font(.rowDetail).foregroundStyle(Color.inkSecondary)
        }
    }

    private var genresCard: some View {
        let genres = BookStats.genreCounts(yearReads)
        return card("Genres") {
            bigNumber("\(genres.filter { $0.name != BookStats.noGenre }.count)", "GENRES")
            barList(Array(genres.prefix(6)))
        }
    }

    private var authorsCard: some View {
        let summary = BookStats.authors(yearReads: yearReads, allReads: allRecords, year: year)
        return card("Authors") {
            bigNumber("\(summary.distinctCount)", summary.distinctCount == 1 ? "AUTHOR" : "AUTHORS")
            Text("\(summary.newCount) \(summary.newCount == 1 ? "was" : "were") new to you.")
                .font(.rowDetail).foregroundStyle(Color.inkSecondary)
            barList(Array(summary.top.prefix(5)))
        }
    }

    private var speedCard: some View {
        let speed = BookStats.finishSpeed(yearReads)
        return card("Finish speed") {
            if let typical = speed.typicalDays {
                bigNumber("\(typical)", "DAYS FOR A TYPICAL BOOK")
                Text("You finished \(speed.withinAWeek) \(speed.withinAWeek == 1 ? "book" : "books") in a week or less.")
                    .font(.rowDetail).foregroundStyle(Color.inkSecondary)
                if let fastest = speed.fastest, let days = fastest.daysToFinish {
                    LabeledContent("Fastest", value: "\(fastest.title) · \(days) \(days == 1 ? "day" : "days")")
                }
                if let slowest = speed.slowest, let days = slowest.daysToFinish, slowest != speed.fastest {
                    LabeledContent("Slowest", value: "\(slowest.title) · \(days) days")
                }
            } else {
                Text("Add start and finish dates to see how fast you read.").font(.rowDetail).foregroundStyle(Color.inkSecondary)
            }
        }
    }

    private var decadesCard: some View {
        let summary = BookStats.decades(yearReads)
        return card("When they were written") {
            if let common = summary.mostCommon {
                bigNumber(common, "MOST COMMON")
                if let oldest = summary.oldest {
                    Text("Oldest: \(oldest.title) (\(String(oldest.publicationYear))).").font(.rowDetail).foregroundStyle(Color.inkSecondary)
                }
                Chart(summary.counts, id: \.name) { item in
                    BarMark(x: .value("Decade", item.name), y: .value("Books", item.count)).foregroundStyle(Color.books)
                }
                .chartYAxis(.hidden)
                .frame(height: 100)
            } else {
                Text("Add a publication year to your books to see this.").font(.rowDetail).foregroundStyle(Color.inkSecondary)
            }
        }
    }

    private var formatsCard: some View {
        let formats = BookStats.formats(yearReads)
        let total = max(formats.reduce(0) { $0 + $1.count }, 1)
        return card("Formats") {
            ForEach(formats, id: \.name) { item in
                HStack {
                    Label(item.name.capitalized, systemImage: BookFormat(rawValue: item.name)?.icon ?? "book")
                        .font(.rowDetail).foregroundStyle(Color.ink)
                    Spacer()
                    Text("\(Int((Double(item.count) / Double(total) * 100).rounded()))%")
                        .font(.rowTitle).foregroundStyle(Color.ink)
                }
            }
        }
    }

    private struct SeriesProgress {
        let name: String
        let total: Int
        let finished: Int
    }

    private var seriesProgress: [SeriesProgress] {
        let grouped: [String: [Book]] = Dictionary(grouping: books.filter { !$0.seriesName.isEmpty }, by: \.seriesName)
        var result: [SeriesProgress] = []
        for (name, members) in grouped {
            let finished = members.filter { $0.status == .finished }.count
            if finished > 0 { result.append(SeriesProgress(name: name, total: members.count, finished: finished)) }
        }
        return result.sorted { lhs, rhs in
            lhs.finished == rhs.finished ? lhs.name < rhs.name : lhs.finished > rhs.finished
        }
    }

    private var seriesCard: some View {
        let groups = seriesProgress
        return Group {
            if !groups.isEmpty {
                card("Series", "In your library") {
                    ForEach(groups.prefix(6), id: \.name) { group in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(group.name).font(.rowTitle).foregroundStyle(Color.ink)
                                Spacer()
                                Text("\(group.finished) of \(group.total)").font(.rowDetail).foregroundStyle(Color.inkSecondary)
                            }
                            ProgressView(value: Double(group.finished) / Double(group.total)).tint(.books)
                        }
                    }
                }
            }
        }
    }

    private func barList(_ items: [NamedCount]) -> some View {
        let maxCount = max(items.map(\.count).max() ?? 1, 1)
        return VStack(spacing: 8) {
            ForEach(items, id: \.name) { item in
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(item.name).font(.rowDetail).foregroundStyle(Color.ink).lineLimit(1)
                        Spacer()
                        Text("\(item.count)").font(.rowDetail).foregroundStyle(Color.inkSecondary)
                    }
                    GeometryReader { proxy in
                        Capsule().fill(Color.booksTint)
                            .overlay(alignment: .leading) {
                                Capsule().fill(Color.books).frame(width: proxy.size.width * CGFloat(item.count) / CGFloat(maxCount))
                            }
                    }
                    .frame(height: 6)
                }
            }
        }
    }
}
