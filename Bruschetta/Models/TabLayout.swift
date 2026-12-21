import Foundation

extension TrackedModule {
    /// The tab a module's full screen lives on when it is pinned.
    var tab: AppTab {
        switch self {
        case .finance: return .finances
        case .workouts: return .workouts
        case .nutrition: return .nutrition
        case .retirement: return .retirement
        case .books: return .books
        }
    }
}

/// Which modules get a tab in the tab bar. The bar holds Overview plus a few pinned modules;
/// any other tracked module opens from its Overview card instead.
enum TabLayout {
    static let storageKey = "pinnedTabs"
    static let maxPinned = 4
    /// Saved when the user unpins everything, so "never customized" and "no tabs" differ.
    private static let emptyMarker = "none"

    /// The pinned modules in tab order. Nothing saved pins the first few tracked modules.
    static func pinned(stored raw: String, modules: Set<TrackedModule>) -> [TrackedModule] {
        if raw == emptyMarker { return [] }
        var seen = Set<TrackedModule>()
        let saved = raw.split(separator: ",").compactMap { TrackedModule(rawValue: String($0)) }
            .filter { seen.insert($0).inserted && modules.contains($0) }
        // Nothing saved, or every saved pin has since been untracked: fall back to the default.
        if saved.isEmpty { return Array(TrackedModule.allCases.filter(modules.contains).prefix(maxPinned)) }
        return Array(saved.prefix(maxPinned))
    }

    static func rawValue(from pinned: [TrackedModule]) -> String {
        pinned.isEmpty ? emptyMarker : pinned.map(\.rawValue).joined(separator: ",")
    }

    static func canPin(_ pinned: [TrackedModule]) -> Bool { pinned.count < maxPinned }

    /// Tracked modules with neither a tab nor a visible Overview card, which the user could not reach.
    static func unreachable(pinned: [TrackedModule], cards: [OverviewCard], modules: Set<TrackedModule>) -> [TrackedModule] {
        let reachable = Set(pinned).union(cards.compactMap(\.module))
        return TrackedModule.allCases.filter { modules.contains($0) && !reachable.contains($0) }
    }
}
