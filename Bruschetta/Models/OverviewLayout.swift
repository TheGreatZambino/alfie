import Foundation

/// A card that can appear on the Overview. Each card belongs to at most one module and is only
/// available while that module is tracked.
enum OverviewCard: String, CaseIterable, Identifiable {
    // Declaration order is the default order on the Overview.
    case weekScores
    case financeRow, workoutsRow, nutritionRow, retirementRow, booksRow

    var id: String { rawValue }

    /// The module that must be tracked for this card to be available. Nil means always available.
    var module: TrackedModule? {
        switch self {
        case .weekScores: return nil
        case .financeRow: return .finance
        case .workoutsRow: return .workouts
        case .nutritionRow: return .nutrition
        case .retirementRow: return .retirement
        case .booksRow: return .books
        }
    }

    /// Row cards share one container, separated by dividers. Other cards stand alone.
    var isRow: Bool { self != .weekScores }

    var displayName: String {
        switch self {
        case .weekScores: return "Weekly scores"
        case .financeRow: return "Finances"
        case .workoutsRow: return "Workouts"
        case .nutritionRow: return "Nutrition"
        case .retirementRow: return "Retirement"
        case .booksRow: return "Reading"
        }
    }

    /// The tab tapping the card opens.
    var tab: AppTab? {
        switch self {
        case .weekScores: return nil
        case .financeRow: return .finances
        case .workoutsRow: return .workouts
        case .nutritionRow: return .nutrition
        case .retirementRow: return .retirement
        case .booksRow: return .books
        }
    }
}

/// Decides which Overview cards show and in what order. The saved layout records the cards the
/// user arranged (in order) and the ones they removed, as `visible;hidden` (comma-separated ids).
/// Any available card in neither list — a newly tracked module, or a card added in an update —
/// is appended, so customizing never hides something the user hasn't seen. Nothing saved means
/// every available card in default order.
enum OverviewLayout {
    static let storageKey = "overviewLayout"

    /// A run of the Overview: one standalone card, or consecutive row cards sharing a container.
    enum Block: Identifiable, Equatable {
        case single(OverviewCard)
        case rows([OverviewCard])

        var id: String {
            switch self {
            case .single(let card): return card.rawValue
            case .rows(let cards): return cards.map(\.rawValue).joined(separator: "+")
            }
        }
    }

    static func isAvailable(_ card: OverviewCard, modules: Set<TrackedModule>) -> Bool {
        card.module.map(modules.contains) ?? true
    }

    static func defaultCards(for modules: Set<TrackedModule>) -> [OverviewCard] {
        OverviewCard.allCases.filter { isAvailable($0, modules: modules) }
    }

    private static func parse(_ text: Substring) -> [OverviewCard] {
        var seen = Set<OverviewCard>()
        return text.split(separator: ",").compactMap { OverviewCard(rawValue: String($0)) }
            .filter { seen.insert($0).inserted }
    }

    /// The cards to show, in order.
    static func cards(stored raw: String, modules: Set<TrackedModule>) -> [OverviewCard] {
        guard !raw.isEmpty else { return defaultCards(for: modules) }
        let parts = raw.split(separator: ";", maxSplits: 1, omittingEmptySubsequences: false)
        let visible = parse(parts[0])
        let hidden = Set(parts.count > 1 ? parse(parts[1]) : [])
        let placed = Set(visible)
        let arranged = visible.filter { isAvailable($0, modules: modules) }
        let fresh = OverviewCard.allCases.filter {
            isAvailable($0, modules: modules) && !placed.contains($0) && !hidden.contains($0)
        }
        return arranged + fresh
    }

    /// The saved form of a layout. Available cards not in `visible` are recorded as removed;
    /// cards for untracked modules are left unrecorded so they appear when the module is tracked.
    static func rawValue(visible: [OverviewCard], modules: Set<TrackedModule>) -> String {
        let shown = Set(visible)
        let hidden = OverviewCard.allCases.filter { !shown.contains($0) && isAvailable($0, modules: modules) }
        return visible.map(\.rawValue).joined(separator: ",") + ";" + hidden.map(\.rawValue).joined(separator: ",")
    }

    static func blocks(_ cards: [OverviewCard]) -> [Block] {
        var result: [Block] = []
        for card in cards {
            if card.isRow, case .rows(let rows)? = result.last {
                result[result.count - 1] = .rows(rows + [card])
            } else {
                result.append(card.isRow ? .rows([card]) : .single(card))
            }
        }
        return result
    }
}
