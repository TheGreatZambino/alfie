import SwiftUI

/// Customize the Overview: which cards show and in what order, and which modules get a tab.
/// Changes save immediately.
struct OverviewEditView: View {
    @Environment(\.dismiss) private var dismiss
    let trackedModules: Set<TrackedModule>
    @AppStorage(OverviewLayout.storageKey) private var layoutRaw = ""
    @AppStorage(TabLayout.storageKey) private var pinnedRaw = ""

    private var cards: [OverviewCard] { OverviewLayout.cards(stored: layoutRaw, modules: trackedModules) }
    private var hiddenCards: [OverviewCard] {
        OverviewCard.allCases.filter { OverviewLayout.isAvailable($0, modules: trackedModules) && !cards.contains($0) }
    }
    private var pinned: [TrackedModule] { TabLayout.pinned(stored: pinnedRaw, modules: trackedModules) }
    private var unpinned: [TrackedModule] {
        TrackedModule.allCases.filter { trackedModules.contains($0) && !pinned.contains($0) }
    }
    private var unreachable: [TrackedModule] {
        TabLayout.unreachable(pinned: pinned, cards: cards, modules: trackedModules)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(cards) { card in
                        Label(card.displayName, systemImage: icon(for: card))
                    }
                    .onMove { source, destination in
                        var updated = cards
                        updated.move(fromOffsets: source, toOffset: destination)
                        saveCards(updated)
                    }
                    .onDelete { offsets in
                        var updated = cards
                        updated.remove(atOffsets: offsets)
                        saveCards(updated)
                    }
                    if cards.isEmpty {
                        Text("No cards. Add one below.").foregroundStyle(Color.inkSecondary)
                    }
                } header: {
                    Text("Overview cards")
                } footer: {
                    Text("Tap a card on the Overview to open its section. Drag to reorder.")
                }

                if !hiddenCards.isEmpty {
                    Section("Available cards") {
                        ForEach(hiddenCards) { card in
                            Button { saveCards(cards + [card]) } label: {
                                Label(card.displayName, systemImage: icon(for: card))
                            }
                        }
                    }
                }

                Section {
                    ForEach(pinned) { module in
                        Label(module.displayName, systemImage: module.icon)
                    }
                    .onMove { source, destination in
                        var updated = pinned
                        updated.move(fromOffsets: source, toOffset: destination)
                        savePinned(updated)
                    }
                    .onDelete { offsets in
                        var updated = pinned
                        updated.remove(atOffsets: offsets)
                        savePinned(updated)
                    }
                } header: {
                    Text("Tab bar")
                } footer: {
                    Text("Overview plus up to \(TabLayout.maxPinned) more. Anything not here opens from its Overview card.")
                }

                if !unpinned.isEmpty {
                    Section("Not in the tab bar") {
                        ForEach(unpinned) { module in
                            Button { savePinned(pinned + [module]) } label: {
                                Label(module.displayName, systemImage: module.icon)
                            }
                            .disabled(!TabLayout.canPin(pinned))
                        }
                    }
                }

                if !unreachable.isEmpty {
                    Section {
                        Label("\(unreachable.map(\.displayName).formatted(.list(type: .and))) has no tab and no Overview card, so you can't open it. Add one of them back.",
                              systemImage: "exclamationmark.triangle")
                            .font(.rowDetail)
                            .foregroundStyle(Color.training)
                    }
                }

                Section {
                    Button("Reset to default", role: .destructive) {
                        layoutRaw = ""
                        pinnedRaw = ""
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Customize")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }

    private func saveCards(_ updated: [OverviewCard]) {
        layoutRaw = OverviewLayout.rawValue(visible: updated, modules: trackedModules)
    }

    private func savePinned(_ updated: [TrackedModule]) {
        pinnedRaw = TabLayout.rawValue(from: Array(updated.prefix(TabLayout.maxPinned)))
    }

    private func icon(for card: OverviewCard) -> String {
        card.module?.icon ?? "circle.hexagongrid"
    }
}
