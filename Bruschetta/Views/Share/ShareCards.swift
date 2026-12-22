import SwiftUI

// MARK: - Workout

struct WorkoutShareCard: View {
    struct Lift { let name: String; let detail: String; let isPR: Bool }

    let name: String
    let date: Date
    let duration: String
    let volume: String
    let exercises: Int
    let prs: Int
    let lifts: [Lift]

    var body: some View {
        ShareCardFrame(eyebrow: date.formatted(.dateTime.weekday(.wide).month().day()), title: name,
                       symbol: "dumbbell.fill", colors: [Color(hex: "#7A2E1E"), Color(hex: "#E0785C")]) {
            ShareBigStat(value: volume, label: "Total volume")
            ShareStatPanel(stats: [(duration, "Time"), ("\(exercises)", exercises == 1 ? "Exercise" : "Exercises"), ("\(prs)", prs == 1 ? "PR" : "PRs")])
            VStack(alignment: .leading, spacing: 9) {
                ForEach(Array(lifts.prefix(5).enumerated()), id: \.offset) { _, lift in
                    HStack(spacing: 6) {
                        if lift.isPR { Image(systemName: "trophy.fill").foregroundStyle(Color.workoutGold) }
                        Text(lift.name).font(.system(size: 15, weight: .bold)).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(lift.detail).font(.system(size: 14, weight: .semibold)).opacity(0.85).lineLimit(1)
                    }
                }
                if lifts.count > 5 { Text("+\(lifts.count - 5) more").font(.system(size: 12, weight: .semibold)).opacity(0.7) }
            }
        }
    }
}

// MARK: - Day of eating

struct EatingShareCard: View {
    struct Meal { let name: String; let detail: String }

    let date: Date
    let calories: String
    let protein: String
    let carbs: String
    let verdict: String?
    let meals: [Meal]

    var body: some View {
        ShareCardFrame(eyebrow: date.formatted(.dateTime.weekday(.wide).month().day()), title: "What I ate",
                       symbol: "fork.knife", colors: [Color(hex: "#6B4E0E"), Color(hex: "#D9A93B")]) {
            ShareBigStat(value: calories, label: "Calories")
            ShareStatPanel(stats: [(protein + " g", "Protein"), (carbs + " g", "Carbs")])
            if let verdict {
                Label(verdict, systemImage: "checkmark.seal.fill")
                    .font(.system(size: 15, weight: .heavy))
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Capsule().fill(.white.opacity(0.2)))
            }
            VStack(alignment: .leading, spacing: 9) {
                ForEach(Array(meals.enumerated()), id: \.offset) { _, meal in
                    HStack {
                        Text(meal.name).font(.system(size: 15, weight: .bold))
                        Spacer()
                        Text(meal.detail).font(.system(size: 14, weight: .semibold)).opacity(0.85)
                    }
                }
            }
        }
    }
}

// MARK: - Book

struct BookShareCard: View {
    let book: Book

    var body: some View {
        ShareCardFrame(eyebrow: eyebrow, title: book.title, symbol: "book.fill",
                       colors: [Color(hex: "#3B2148"), Color(hex: "#9A66AE")]) {
            HStack(alignment: .bottom, spacing: 16) {
                BookCoverView(book: book, width: 130)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .shadow(color: .black.opacity(0.35), radius: 10, y: 6)
                VStack(alignment: .leading, spacing: 6) {
                    if !book.author.isEmpty { Text("by \(book.author)").font(.system(size: 15, weight: .semibold)) }
                    if let read = book.currentRead, read.halfStarRating > 0 {
                        HStack(spacing: 2) {
                            ForEach(1...5, id: \.self) { star in
                                Image(systemName: Double(star) <= Double(read.halfStarRating) / 2 ? "star.fill"
                                      : (Double(star) - 0.5 == Double(read.halfStarRating) / 2 ? "star.leadinghalf.filled" : "star"))
                            }
                        }.font(.system(size: 14)).foregroundStyle(Color.workoutGold)
                    }
                }
            }
            if book.status == .reading, book.pageCount > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: min(book.progressFraction, 1)).tint(.white)
                    Text("Page \(book.currentPage) of \(book.pageCount)").font(.system(size: 13, weight: .semibold)).opacity(0.85)
                }
            }
            if book.totalPagesLogged > 0 || book.totalMinutesLogged > 0 {
                ShareStatPanel(stats: [("\(book.totalPagesLogged)", "Pages"), ("\(book.totalMinutesLogged / 60)h \(book.totalMinutesLogged % 60)m", "Reading")])
            }
        }
    }

    private var eyebrow: String {
        switch book.status {
        case .reading: return "Currently reading"
        case .finished: return "Just finished"
        default: return "On my shelf"
        }
    }
}
