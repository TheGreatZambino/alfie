import SwiftUI

/// One page of the "how to use the app" tour. Shared between the tour steps appended to
/// first-run onboarding and the standalone replay presented from Settings.
enum TourPage: Hashable {
    case overview
    case finance
    case workouts
    case nutrition
    case retirement
    case books
    case restaurants
    case privacy

    /// Overview is always shown; the rest only appear for modules the user is tracking.
    /// Privacy always closes out the tour, regardless of which modules are enabled.
    static func pages(for modules: Set<TrackedModule>) -> [TourPage] {
        var pages: [TourPage] = [.overview]
        if modules.contains(.finance) { pages.append(.finance) }
        if modules.contains(.workouts) { pages.append(.workouts) }
        if modules.contains(.nutrition) { pages.append(.nutrition) }
        if modules.contains(.retirement) { pages.append(.retirement) }
        if modules.contains(.books) { pages.append(.books) }
        if modules.contains(.restaurants) { pages.append(.restaurants) }
        pages.append(.privacy)
        return pages
    }

    var icon: String {
        switch self {
        case .overview: return "house.fill"
        case .finance: return "wallet.bifold.fill"
        case .workouts: return "figure.strengthtraining.traditional"
        case .nutrition: return "fork.knife"
        case .retirement: return "chart.line.uptrend.xyaxis"
        case .books: return "books.vertical.fill"
        case .restaurants: return "mappin.and.ellipse"
        case .privacy: return "lock.fill"
        }
    }

    var color: Color {
        switch self {
        case .overview: return .ink
        case .finance: return .money
        case .workouts: return .training
        case .nutrition: return .food
        case .retirement: return .retirement
        case .books: return .books
        case .restaurants: return .restaurants
        case .privacy: return .ink
        }
    }

    var eyebrow: String {
        switch self {
        case .overview: return "YOUR HOME BASE"
        case .finance: return "FINANCES"
        case .workouts: return "WORKOUTS"
        case .nutrition: return "NUTRITION"
        case .retirement: return "RETIREMENT"
        case .books: return MacApp.isMac ? "BOOKS" : "BOOKS · ALFIE TRACK PLUS"
        case .restaurants: return MacApp.isMac ? "RESTAURANTS" : "RESTAURANTS · ALFIE TRACK PLUS"
        case .privacy: return "YOUR DATA"
        }
    }

    var headline: String {
        switch self {
        case .overview: return "Start on Overview"
        case .finance: return "Track where your money goes"
        case .workouts: return "Log strength, track cardio automatically"
        case .nutrition: return "Log food, hit your macros"
        case .retirement: return "See if you're on track to retire"
        case .books: return "Keep your reading life in one place"
        case .restaurants: return "Remember every place you've eaten"
        case .privacy: return "Your data stays on your device"
        }
    }

    var bullets: [String] {
        switch self {
        case .overview:
            return [
                "See a weekly score for every pillar you're tracking, at a glance",
                "Tap any row — Finances, Workouts, Nutrition — to jump straight into that tab",
                "The gear icon in the corner opens Settings, including which pillars you track",
            ]
        case .finance:
            return [
                "Tap + to log a transaction in seconds",
                "See what's left to spend this pay period, and where the rest is going",
                "Keep an eye on bills, savings, and spending trends",
            ]
        case .workouts:
            return [
                "Start a workout in one tap from a template — or build your own",
                MacApp.isMac ? "Log cardio and steps alongside your lifting" : "Cardio and steps sync in automatically from Apple Health",
                "Watch your weekly sessions and step count stack up against your goals",
            ]
        case .nutrition:
            return [
                "Scan a barcode, search, or reuse a recent item to log food",
                "See calories and macros vs. your daily goals as you go",
                "Entries sort themselves into breakfast, lunch, dinner, and snacks",
            ]
        case .retirement:
            return [
                "Set up your household and add your retirement accounts, like a 401(k) or IRA",
                "See projected savings and whether you're on track, with warnings when contributions near annual limits",
                "Adjust assumptions, Social Security, and taxes to simulate your income in retirement",
            ]
        case .books:
            return [
                "Add books to your library, track progress, and log reading sessions",
                "Set reading goals and see stats, streaks, and a yearly recap",
                MacApp.isMac ? "Import your Goodreads library to get started fast" : "Books is part of Alfie Track Plus — $4.99/month unlocks it, along with Restaurants",
            ]
        case .restaurants:
            return [
                "Save places you've been or want to try, with notes and ratings",
                "Look back at what you ordered and what you'd get again",
                MacApp.isMac ? "Share your favorites with friends" : "Restaurants is part of Alfie Track Plus — $4.99/month unlocks it, along with Books",
            ]
        case .privacy:
            return [
                "Every transaction, workout, and meal you log is stored locally on your device — not on a server we run",
                "We're never able to see your amounts, exercises, or what you ate",
                "We only track anonymous usage counts, like how many people log a transaction or finish a workout, so we know which features are worth improving",
            ]
        }
    }
}

/// Small call-to-action shown at the end of the tour — in first-run onboarding and the
/// standalone replay from Settings — pointing new users toward Alfie Plus.
struct SupportAlfieSection: View {
    var isOnboarding: Bool = false

    @State private var showPaywall = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.training)
                Text(isOnboarding ? "Unlock Books & Restaurants" : "Get more from Alfie Track")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.ink)
            }

            Text("Alfie Track Plus is $4.99/month and unlocks Books and Restaurants tracking, while supporting ongoing development. Everything else stays free.")
                .font(.system(size: 13))
                .lineSpacing(2)
                .foregroundStyle(Color.inkSecondary)

            Button {
                showPaywall = true
            } label: {
                Text("See Alfie Track Plus")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.training)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.cardBorder, lineWidth: 1)
        )
        .padding(.top, 20)
        .sheet(isPresented: $showPaywall) {
            PlusPaywallView()
        }
    }
}

/// Icon badge + headline + bullet list for one tour page. Used inline by both the
/// onboarding flow and the standalone tour replay.
struct TourPageView: View {
    let page: TourPage

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // The privacy page is the last and tallest; dropping its badge keeps the
            // Alfie Track Plus call-to-action on screen without scrolling.
            if page != .privacy {
                IconBadge(systemName: page.icon, color: page.color, size: 52, shape: .roundedSquare(radius: 16))
            }

            Text(page.eyebrow)
                .eyebrowStyle(color: page.color)

            Text(page.headline)
                .font(.system(size: 30, weight: .bold))
                .tracking(-0.4)
                .lineSpacing(2)
                .foregroundStyle(Color.ink)

            VStack(alignment: .leading, spacing: 12) {
                ForEach(page.bullets, id: \.self) { bullet in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(page.color)
                            .padding(.top, 1)
                        Text(bullet)
                            .font(.system(size: 15))
                            .lineSpacing(3)
                            .foregroundStyle(Color.inkSecondary)
                    }
                }
            }
            .padding(.top, 4)
        }
    }
}
