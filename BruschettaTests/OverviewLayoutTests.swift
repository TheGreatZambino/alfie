import Testing
@testable import Bruschetta

struct OverviewLayoutTests {
    private let original: Set<TrackedModule> = [.finance, .workouts, .nutrition]

    @Test func defaultLayoutMatchesTheOriginalOverview() {
        #expect(OverviewLayout.cards(stored: "", modules: original)
                == [.weekScores, .financeRow, .workoutsRow, .nutritionRow])
    }

    @Test func defaultLayoutOnlyIncludesTrackedModules() {
        #expect(OverviewLayout.cards(stored: "", modules: [.workouts])
                == [.weekScores, .workoutsRow])
    }

    @Test func booksRowAppearsLastWhenBooksIsTracked() {
        #expect(OverviewLayout.cards(stored: "", modules: original.union([.books])).last == .booksRow)
    }

    @Test func savedOrderIsRespectedAndUntrackedCardsDropped() {
        let stored = OverviewLayout.rawValue(visible: [.booksRow, .weekScores, .financeRow], modules: original.union([.books]))
        #expect(OverviewLayout.cards(stored: stored, modules: [.finance, .books])
                == [.booksRow, .weekScores, .financeRow])
        #expect(OverviewLayout.cards(stored: stored, modules: [.finance])
                == [.weekScores, .financeRow])
    }

    @Test func removedCardsStayRemoved() {
        let stored = OverviewLayout.rawValue(visible: [.weekScores, .financeRow, .workoutsRow], modules: original)
        #expect(OverviewLayout.cards(stored: stored, modules: original) == [.weekScores, .financeRow, .workoutsRow])
    }

    @Test func cardOfAModuleTrackedLaterAppearsInACustomLayout() {
        // Saved while Books was untracked, so booksRow was never recorded as removed.
        let stored = OverviewLayout.rawValue(visible: [.financeRow, .weekScores], modules: original)
        let cards = OverviewLayout.cards(stored: stored, modules: original.union([.books]))
        #expect(cards == [.financeRow, .weekScores, .booksRow])
    }

    @Test func untouchedCardsAreAppendedButRemovedOnesAreNot() {
        // The saved layout predates booksRow, which was neither placed nor removed.
        let stored = "weekScores,financeRow;workoutsRow,nutritionRow"
        let cards = OverviewLayout.cards(stored: stored, modules: original.union([.books]))
        #expect(cards == [.weekScores, .financeRow, .booksRow])
    }

    @Test func emptyLayoutRoundTrips() {
        let raw = OverviewLayout.rawValue(visible: [], modules: original)
        #expect(OverviewLayout.cards(stored: raw, modules: original).isEmpty)
        let cards: [OverviewCard] = [.nutritionRow, .weekScores]
        #expect(OverviewLayout.cards(stored: OverviewLayout.rawValue(visible: cards, modules: original), modules: original) == cards)
    }

    @Test func consecutiveRowsShareOneBlock() {
        let blocks = OverviewLayout.blocks([.weekScores, .financeRow, .workoutsRow, .nutritionRow])
        #expect(blocks == [.single(.weekScores), .rows([.financeRow, .workoutsRow, .nutritionRow])])
    }

    @Test func rowsSplitAroundAStandaloneCard() {
        let blocks = OverviewLayout.blocks([.financeRow, .weekScores, .booksRow])
        #expect(blocks == [.rows([.financeRow]), .single(.weekScores), .rows([.booksRow])])
    }
}

struct TabLayoutTests {
    @Test func defaultPinsFirstFourTrackedModules() {
        let all = Set(TrackedModule.allCases)
        #expect(TabLayout.pinned(stored: "", modules: all) == [.finance, .workouts, .nutrition, .retirement])
        #expect(TabLayout.pinned(stored: "", modules: [.finance, .workouts, .nutrition]) == [.finance, .workouts, .nutrition])
    }

    @Test func savedPinsKeepOrderAndDropUntrackedModules() {
        let raw = TabLayout.rawValue(from: [.books, .finance, .retirement])
        #expect(TabLayout.pinned(stored: raw, modules: [.books, .finance]) == [.books, .finance])
    }

    @Test func pinsAreCappedAndDeduplicated() {
        let raw = "finance,finance,workouts,nutrition,retirement,books"
        #expect(TabLayout.pinned(stored: raw, modules: Set(TrackedModule.allCases)).count == TabLayout.maxPinned)
    }

    @Test func unpinningEverythingIsRemembered() {
        let raw = TabLayout.rawValue(from: [])
        #expect(TabLayout.pinned(stored: raw, modules: [.finance]).isEmpty)
    }

    @Test func pinsFallBackToDefaultWhenAllSavedModulesAreUntracked() {
        #expect(TabLayout.pinned(stored: "books", modules: [.finance]) == [.finance])
    }

    @Test func detectsModulesWithNoWayToOpenThem() {
        let missing = TabLayout.unreachable(pinned: [.finance], cards: [.financeRow, .weekScores], modules: [.finance, .books])
        #expect(missing == [.books])
        #expect(TabLayout.unreachable(pinned: [.finance], cards: [.booksRow], modules: [.finance, .books]).isEmpty)
    }
}
