import Foundation

extension TrackedModule {
    /// The tab a module's full screen lives on when it is pinned. Retirement shares the
    /// Finances tab, behind a switcher at the top.
    var tab: AppTab {
        switch self {
        case .finance, .retirement: return .finances
        case .workouts: return .workouts
        case .nutrition: return .nutrition
        case .books: return .books
        case .restaurants: return .restaurants
        }
    }
}

/// Which modules get a tab in the tab bar. The bar holds Overview, a few pinned modules, and a
/// More tab listing every other tracked module. Retirement has no tab of its own: it lives on the
/// Finances tab, so it only gets one when Finances isn't tracked.
enum TabLayout {
    static let storageKey = "pinnedTabs"
    static let maxPinned = 3
    /// Saved when the user unpins everything, so "never customized" and "no tabs" differ.
    private static let emptyMarker = "none"

    /// The tracked modules that can hold a tab or a More row, in default order. Books and Restaurants come last so
    /// they only land in the tab bar by default when there is room to spare.
    static func entries(modules: Set<TrackedModule>) -> [TrackedModule] {
        let order: [TrackedModule] = [.finance, .workouts, .nutrition, .retirement, .books, .restaurants]
        return order.filter { module in
            guard modules.contains(module) else { return false }
            return !(module == .retirement && modules.contains(.finance))
        }
    }

    /// The pinned modules in tab order. Nothing saved pins the first few entries, Books excepted
    /// unless nothing else would fill the bar.
    static func pinned(stored raw: String, modules: Set<TrackedModule>) -> [TrackedModule] {
        if raw == emptyMarker { return [] }
        let available = entries(modules: modules)
        var seen = Set<TrackedModule>()
        let saved = raw.split(separator: ",").compactMap { TrackedModule(rawValue: String($0)) }
            // A saved Retirement pin follows it into the Finances tab.
            .map { $0 == .retirement && modules.contains(.finance) ? TrackedModule.finance : $0 }
            .filter { available.contains($0) && seen.insert($0).inserted }
        // Nothing saved, or every saved pin has since been untracked: fall back to the default.
        if saved.isEmpty {
            let primary = available.filter { $0 != .books && $0 != .restaurants }
            return Array((primary.isEmpty ? available : primary).prefix(maxPinned))
        }
        return Array(saved.prefix(maxPinned))
    }

    /// The entries without a tab, shown on the More tab.
    static func more(pinned: [TrackedModule], modules: Set<TrackedModule>) -> [TrackedModule] {
        entries(modules: modules).filter { !pinned.contains($0) }
    }

    static func rawValue(from pinned: [TrackedModule]) -> String {
        pinned.isEmpty ? emptyMarker : pinned.map(\.rawValue).joined(separator: ",")
    }

    static func canPin(_ pinned: [TrackedModule]) -> Bool { pinned.count < maxPinned }
}
