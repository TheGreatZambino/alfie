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
            let shown = lifts.count > 6 ? 5 : min(lifts.count, 6)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(lifts.prefix(shown).enumerated()), id: \.offset) { i, lift in
                    if i > 0 { Divider().overlay(.white.opacity(0.25)) }
                    HStack(spacing: 10) {
                        Image(systemName: lift.isPR ? "trophy.fill" : "dumbbell.fill")
                            .font(.system(size: lift.isPR ? 18 : 14))
                            .foregroundStyle(lift.isPR ? Color.workoutGold : .white.opacity(0.6))
                            .frame(width: 22)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(lift.name).font(.system(size: 17, weight: .bold)).lineLimit(2).minimumScaleFactor(0.8)
                            Text(lift.detail).font(.system(size: 13, weight: .semibold)).opacity(0.85).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxHeight: .infinity)
                }
                if lifts.count > shown {
                    Divider().overlay(.white.opacity(0.25))
                    Text("+\(lifts.count - shown) more exercises").font(.system(size: 13, weight: .semibold)).opacity(0.75)
                        .frame(maxHeight: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 16)
            .frame(maxHeight: .infinity)
            .layoutPriority(1)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(0.12)))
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

// MARK: - Restaurant review

struct RestaurantReviewShareCard: View {
    let name: String
    let address: String
    let rating: Int
    let notes: String
    let photo: UIImage?

    var body: some View {
        ShareCardFrame(eyebrow: "Restaurant review", title: name, symbol: "fork.knife",
                       colors: [Color(hex: "#7A1F2B"), Color(hex: "#E0605A")]) {
            if let photo {
                Image(uiImage: photo)
                    .resizable().scaledToFill()
                    .frame(height: 190)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .shadow(color: .black.opacity(0.3), radius: 8, y: 4)
            }
            if !address.isEmpty {
                Label(address, systemImage: "mappin.and.ellipse")
                    .font(.system(size: 12, weight: .semibold)).opacity(0.85).lineLimit(2)
            }
            if rating > 0 {
                HStack(spacing: 4) {
                    ForEach(1...5, id: \.self) { star in
                        Image(systemName: star <= rating ? "star.fill" : "star")
                            .foregroundStyle(star <= rating ? Color.workoutGold : .white.opacity(0.5))
                    }
                }
                .font(.system(size: 30))
            }
            let trimmed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                Text(trimmed)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .lineLimit(7).minimumScaleFactor(0.8)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white.opacity(0.16)))
            }
        }
    }
}
