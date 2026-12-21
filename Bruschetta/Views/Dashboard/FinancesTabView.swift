import SwiftUI

/// The two screens that share the Finances tab.
enum FinanceSection: String, CaseIterable, Identifiable {
    case finances
    case retirement

    var id: String { rawValue }

    var title: String {
        switch self {
        case .finances: return "Finances"
        case .retirement: return "Retirement"
        }
    }

    var module: TrackedModule { self == .finances ? .finance : .retirement }
}

/// The Finances tab. Budgeting and Retirement sit behind a switcher at the top when both are
/// tracked; with only one tracked it shows that screen on its own.
struct FinancesTabView: View {
    let trackedModules: Set<TrackedModule>
    @Binding var section: FinanceSection

    private var sections: [FinanceSection] {
        FinanceSection.allCases.filter { trackedModules.contains($0.module) }
    }

    private var current: FinanceSection {
        sections.contains(section) ? section : (sections.first ?? .finances)
    }

    var body: some View {
        // A stack, not a safe-area inset: each screen has its own NavigationStack, which would
        // draw under an inset instead of making room for it.
        VStack(spacing: 0) {
            if sections.count > 1 {
                Picker("Section", selection: Binding(get: { current }, set: { section = $0 })) {
                    ForEach(sections) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 4)
            }
            switch current {
            case .finances: DashboardView()
            case .retirement: RetirementView()
            }
        }
        .background(Color.paper.ignoresSafeArea())
    }
}
