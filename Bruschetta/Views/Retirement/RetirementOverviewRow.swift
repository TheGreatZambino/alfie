import SwiftUI
import SwiftData

/// The Retirement card on the Overview: total saved across retirement and investment accounts.
struct RetirementOverviewRow: View {
    @Query private var accounts: [RetirementAccount]
    let action: () -> Void

    private var total: Double { accounts.reduce(0) { $0 + $1.balance } }

    var body: some View {
        PillarRow(
            pillar: .retirement,
            label: "RETIREMENT",
            heroValue: total.formatted(.currency(code: "USD").precision(.fractionLength(0))),
            supporting: accounts.isEmpty ? "add your accounts" : "saved · \(accounts.count) \(accounts.count == 1 ? "account" : "accounts")",
            visualHeight: nil
        ) {
            EmptyView()
        } action: {
            action()
        }
    }
}
