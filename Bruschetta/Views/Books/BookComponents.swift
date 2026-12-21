import SwiftUI

/// Half-star rating control. Tapping the left half of a star gives a half rating; tapping the
/// current value again clears it.
struct StarRatingView: View {
    @Binding var halfStars: Int
    var size: CGFloat = 28

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<5, id: \.self) { index in
                Image(systemName: symbol(for: index))
                    .font(.system(size: size))
                    .foregroundStyle(Color.books)
                    .frame(width: size + 2, height: size + 2)
                    .contentShape(Rectangle())
                    .gesture(
                        SpatialTapGesture().onEnded { event in
                            let value = index * 2 + (event.location.x < (size + 2) / 2 ? 1 : 2)
                            halfStars = halfStars == value ? 0 : value
                        }
                    )
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Rating")
        .accessibilityValue(halfStars == 0 ? "Not rated" : "\(Double(halfStars) / 2) of 5 stars")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: halfStars = min(10, halfStars + 1)
            case .decrement: halfStars = max(0, halfStars - 1)
            @unknown default: break
            }
        }
    }

    private func symbol(for index: Int) -> String {
        let remaining = halfStars - index * 2
        if remaining >= 2 { return "star.fill" }
        if remaining == 1 { return "star.leadinghalf.filled" }
        return "star"
    }
}

/// A book cover from stored data, falling back to a plain tile with the title.
struct BookCoverView: View {
    let book: Book
    var width: CGFloat = 56

    var body: some View {
        Group {
            if let data = book.coverData, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    Color.booksTint
                    Text(book.title)
                        .font(.system(size: max(8, width / 6), weight: .semibold))
                        .foregroundStyle(Color.books)
                        .multilineTextAlignment(.center)
                        .padding(4)
                        .minimumScaleFactor(0.6)
                }
            }
        }
        .frame(width: width, height: width * 1.5)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.cardBorder, lineWidth: 1))
        .accessibilityHidden(true)
    }
}

struct BookFilterChip: View {
    let title: String
    var systemImage: String?
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title)
            }
            .font(.rowDetail)
            .foregroundStyle(isOn ? Color.white : Color.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(isOn ? Color.booksFill : Color.card, in: Capsule())
            .overlay(Capsule().strokeBorder(isOn ? Color.clear : Color.cardBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// A library row: cover, title, author, series, status, rating, and progress for books being read.
struct BookRow: View {
    let book: Book

    var body: some View {
        HStack(spacing: 14) {
            BookCoverView(book: book, width: 50)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(book.title)
                        .font(.rowTitle)
                        .foregroundStyle(Color.ink)
                        .lineLimit(2)
                    if book.isFavorite {
                        Image(systemName: "heart.fill").font(.system(size: 11)).foregroundStyle(Color.books)
                    }
                }
                if !book.author.isEmpty {
                    Text(book.author).font(.rowDetail).foregroundStyle(Color.inkSecondary).lineLimit(1)
                }
                if !book.seriesName.isEmpty {
                    Text(book.seriesLabel).font(.rowDetail).foregroundStyle(Color.inkTertiary).lineLimit(1)
                }
                HStack(spacing: 8) {
                    Label(book.status.displayName, systemImage: book.status.icon)
                        .font(.rowDetail)
                        .foregroundStyle(Color.books)
                    if book.halfStarRating > 0 {
                        HStack(spacing: 2) {
                            Image(systemName: "star.fill")
                            Text(book.rating.formatted(.number.precision(.fractionLength(0...1))))
                        }
                        .font(.rowDetail)
                        .foregroundStyle(Color.inkSecondary)
                    }
                }
                if book.status == .reading, book.pageCount > 0 {
                    ProgressView(value: book.progressFraction).tint(.books)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardStyle(radius: 18)
        .accessibilityElement(children: .combine)
    }
}

/// A date row that can be switched on or off, since start/finish dates are optional.
struct OptionalDateRow: View {
    let label: String
    @Binding var date: Date?

    var body: some View {
        if let value = date {
            DatePicker(label, selection: Binding(get: { value }, set: { date = $0 }), displayedComponents: .date)
            Button("Clear \(label.lowercased()) date", role: .destructive) { date = nil }
                .font(.rowDetail)
        } else {
            Button("Set \(label.lowercased()) date") { date = Date() }
        }
    }
}

/// Where a book's saved sessions add up.
extension Book {
    var totalPagesLogged: Int { (sessions ?? []).reduce(0) { $0 + $1.pagesRead } }
    var totalMinutesLogged: Int { (sessions ?? []).reduce(0) { $0 + $1.minutes } }
}
