import SwiftUI
import SwiftData

struct SavingsAccountsSettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var savingsAccounts: [SavingsAccount]
    @Query(sort: \RetirementAccount.name) private var retirementAccounts: [RetirementAccount]

    @State private var editingAccount: SavingsAccount?
    @State private var editingRetirement: RetirementAccount?
    @State private var showAddRetirement = false
    @State private var showQuickUpdate = false

    private var limitWarnings: [ContributionWarning] {
        ContributionLimitChecker.warnings(
            entries: retirementAccounts.map {
                .init(type: $0.type, ownerOrder: $0.ownerOrder, monthlyEmployeeContribution: $0.monthlyEmployeeContribution)
            },
            ageAtEndOfYearByOwner: Dictionary(uniqueKeysWithValues: people.map { ($0.order, $0.ageAtEndOfYear) })
        )
    }

    private func message(for warning: ContributionWarning) -> String {
        let amount = warning.annualAmount.formatted(.currency(code: "USD").precision(.fractionLength(0)))
        let limit = warning.limit.formatted(.currency(code: "USD").precision(.fractionLength(0)))
        let who: String
        if isCouple, let owner = people.first(where: { $0.order == warning.ownerOrder }) {
            who = "\(owner.displayName(fallbackIndex: owner.order))'s "
        } else {
            who = "Your "
        }
        return "\(who)\(warning.group.title) contributions of \(amount) a year are over the \(limit) limit."
    }

    @Query private var plans: [RetirementPlan]
    @Query(sort: \PlanPerson.order) private var people: [PlanPerson]

    private var isCouple: Bool { plans.first?.isCouple ?? false }

    private func retirementSubtitle(_ account: RetirementAccount) -> String {
        var parts = [account.type.rawValue]
        if isCouple, let owner = people.first(where: { $0.order == account.ownerOrder }) {
            parts.append(owner.displayName(fallbackIndex: owner.order))
        }
        if account.monthlyContribution > 0 {
            parts.append("+\(account.monthlyContribution.formatted(.currency(code: "USD").precision(.fractionLength(0))))/mo")
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        List {
            Section {
                ForEach(savingsAccounts) { account in
                    Button {
                        editingAccount = account
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(account.name)
                                    .foregroundStyle(.primary)
                                if account.allocationPerPaycheck > 0 {
                                    Text("\(account.allocationPerPaycheck, format: .currency(code: "USD"))/paycheck")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Text(account.balance, format: .currency(code: "USD"))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } footer: {
                Text("Savings is treated as cash — if a pay period ends with non-bill spending below zero, the shortfall is automatically pulled from this balance. Set an amount per paycheck to have it counted as committed funds. Investments are added below.")
            }

            if !limitWarnings.isEmpty {
                Section {
                    ForEach(limitWarnings) { warning in
                        Label {
                            Text(message(for: warning)).font(.system(size: 14))
                        } icon: {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color.training)
                        }
                    }
                } header: {
                    Text("Contribution limits")
                } footer: {
                    Text("Compared with IRS \(ContributionLimits.current.taxYear) limits. Employer contributions aren't counted.")
                }
            }

            if !retirementAccounts.isEmpty {
                Section {
                    Button { showQuickUpdate = true } label: {
                        Label("Update all retirement balances", systemImage: "arrow.triangle.2.circlepath")
                    }
                } footer: {
                    Text("Retirement balances are entered by hand. Updating them monthly keeps your projections accurate.")
                }
            }

            ForEach(TaxBucket.allCases) { bucket in
                let bucketAccounts = retirementAccounts.filter { $0.bucket == bucket }
                if !bucketAccounts.isEmpty {
                    Section {
                        ForEach(bucketAccounts) { account in
                            Button { editingRetirement = account } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(account.name).foregroundStyle(.primary)
                                        HStack(spacing: 6) {
                                            Text(retirementSubtitle(account))
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                            FreshnessBadge(account: account)
                                        }
                                    }
                                    Spacer()
                                    Text(account.balance, format: .currency(code: "USD"))
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .onDelete { offsets in
                            for index in offsets { modelContext.delete(bucketAccounts[index]) }
                            try? modelContext.save()
                        }
                    } header: {
                        Text("Investments · \(bucket.title) · \(bucketAccounts.reduce(0) { $0 + $1.balance }.formatted(.currency(code: "USD").precision(.fractionLength(0))))")
                    } footer: {
                        Text(bucket.explanation)
                    }
                }
            }

            Section {
                Button {
                    showAddRetirement = true
                } label: {
                    Label("Add Investment or Retirement Account", systemImage: "plus.circle.fill")
                }
            } footer: {
                Text("Your 401(k), IRA, Roth and brokerage accounts are your investments. Enter each one once here: it appears as Investments on the Finances tab and feeds the Retirement tab. Contributions paid from take-home pay (IRAs, brokerage) count as committed funds each paycheck; 401(k) and 403(b) contributions are already out of your paycheck.")
            }
        }
        .alfieListStyle()
        .navigationTitle("Savings")
        .sheet(item: $editingAccount) { account in
            SavingsAccountEditView(account: account)
        }
        .sheet(item: $editingRetirement) { account in
            RetirementAccountForm(account: account, isCouple: isCouple, people: people)
        }
        .sheet(isPresented: $showQuickUpdate) {
            QuickUpdateBalancesView(accounts: retirementAccounts)
        }
        .sheet(isPresented: $showAddRetirement) {
            RetirementAccountForm(account: nil, isCouple: isCouple, people: people)
        }
    }
}

private struct SavingsAccountEditView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let account: SavingsAccount

    @State private var balanceText: String = ""
    @State private var allocationText: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    CurrencyTextField(placeholder: "Balance", text: $balanceText)
                } footer: {
                    Text("Set this to your actual current \(account.name.lowercased()) balance.")
                }

                Section {
                    CurrencyTextField(placeholder: "Allocate per Paycheck", text: $allocationText)
                } footer: {
                    Text("How much you set aside for \(account.name.lowercased()) each paycheck. This is counted as committed funds on the Finances tab.")
                }
            }
            .alfieListStyle()
            .navigationTitle(account.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(Double(balanceText) == nil)
                }
            }
            .onAppear {
                balanceText = String(format: "%.2f", account.balance)
                allocationText = String(format: "%.2f", account.allocationPerPaycheck)
            }
        }
    }

    private func save() {
        guard let balance = Double(balanceText) else { return }
        account.balance = balance
        account.allocationPerPaycheck = Double(allocationText) ?? 0
        try? modelContext.save()
        dismiss()
    }
}
