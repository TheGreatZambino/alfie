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
    @Test func defaultPinsFinancesWorkoutsAndNutritionAndLeavesBooksInMore() {
        let all = Set(TrackedModule.allCases)
        let pinned = TabLayout.pinned(stored: "", modules: all)
        #expect(pinned == [.finance, .workouts, .nutrition])
        #expect(TabLayout.more(pinned: pinned, modules: all) == [.books])
    }

    @Test func booksOnlyGetsATabByDefaultWhenItIsTheOnlyModule() {
        #expect(TabLayout.pinned(stored: "", modules: [.books]) == [.books])
        #expect(TabLayout.pinned(stored: "", modules: [.finance, .books]) == [.finance])
    }

    @Test func retirementSharesTheFinancesTab() {
        #expect(TrackedModule.retirement.tab == TrackedModule.finance.tab)
        #expect(TabLayout.entries(modules: [.finance, .retirement]) == [.finance])
        #expect(TabLayout.entries(modules: [.retirement, .books]) == [.retirement, .books])
    }

    @Test func savedRetirementPinMovesToFinances() {
        let raw = TabLayout.rawValue(from: [.retirement, .workouts])
        #expect(TabLayout.pinned(stored: raw, modules: [.finance, .retirement, .workouts]) == [.finance, .workouts])
    }

    @Test func savedPinsKeepOrderAndDropUntrackedModules() {
        let raw = TabLayout.rawValue(from: [.books, .finance, .workouts])
        #expect(TabLayout.pinned(stored: raw, modules: [.books, .finance]) == [.books, .finance])
    }

    @Test func pinsAreCappedAndDeduplicated() {
        let raw = "finance,finance,workouts,nutrition,books"
        let pinned = TabLayout.pinned(stored: raw, modules: Set(TrackedModule.allCases))
        #expect(pinned == [.finance, .workouts, .nutrition])
        #expect(pinned.count == TabLayout.maxPinned)
    }

    @Test func unpinningEverythingIsRemembered() {
        let raw = TabLayout.rawValue(from: [])
        #expect(TabLayout.pinned(stored: raw, modules: [.finance]).isEmpty)
        #expect(TabLayout.more(pinned: [], modules: [.finance]) == [.finance])
    }

    @Test func pinsFallBackToDefaultWhenAllSavedModulesAreUntracked() {
        #expect(TabLayout.pinned(stored: "books", modules: [.finance]) == [.finance])
    }
}
