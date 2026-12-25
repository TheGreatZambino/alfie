import SwiftUI
import SwiftData

/// "Updated 12d ago", tinted amber after 30 days and red after 90.
struct FreshnessBadge: View {
    let account: RetirementAccount

    var body: some View {
        Text(label)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.14), in: Capsule())
    }

    private var label: String {
        guard let days = account.daysSinceUpdate else { return "Not confirmed" }
        if days <= 0 { return "Updated today" }
        return "Updated \(days)d ago"
    }

    private var color: Color {
        switch account.freshness {
        case .fresh: return .money
        case .aging: return .food
        case .stale: return .training
        }
    }
}

// MARK: - Add / edit

struct RetirementAccountForm: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let account: RetirementAccount?
    let isCouple: Bool
    let people: [PlanPerson]

    @State private var name = ""
    @State private var type: RetirementAccountType = .k401
    @State private var ownerOrder = 0
    @State private var balanceText = ""
    @State private var employeeText = ""
    @State private var employerText = ""
    @State private var stockPercent: Double = 60
    @State private var costBasisText = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                    Picker("Type", selection: $type) {
                        ForEach(RetirementAccountType.allCases) { Text($0.rawValue).tag($0) }
                    }
                    if isCouple {
                        Picker("Owner", selection: $ownerOrder) {
                            ForEach(people.prefix(2)) { person in
                                Text(person.displayName(fallbackIndex: person.order)).tag(person.order)
                            }
                        }
                    }
                } footer: {
                    Text("\(type.rawValue) is taxed as \(type.bucket.title.lowercased()). \(type.bucket.explanation)")
                }

                Section {
                    CurrencyTextField(placeholder: "Balance", text: $balanceText)
                } footer: {
                    Text("Set this to your actual current balance.")
                }

                Section {
                    HStack {
                        Text("You add")
                        Spacer()
                        CurrencyTextField(placeholder: "0", text: $employeeText).frame(maxWidth: 120)
                    }
                    if type.bucket != .taxable {
                        HStack {
                            Text("Employer adds")
                            Spacer()
                            CurrencyTextField(placeholder: "0", text: $employerText).frame(maxWidth: 120)
                        }
                    }
                } header: {
                    Text("Monthly contributions")
                } footer: {
                    Text(type.isPaidFromTakeHome ? "Include your employer match or profit sharing as \"Employer adds\". What you add is counted as committed funds in your budget each paycheck. Contributions are assumed to continue until retirement." : "Include your employer match or profit sharing as \"Employer adds\". Payroll contributions come out before your paycheck, so they aren't counted against your budget. Contributions are assumed to continue until retirement.")
                }

                if type.bucket == .taxable {
                    Section {
                        CurrencyTextField(placeholder: "Cost basis", text: $costBasisText)
                    } header: {
                        Text("Cost basis")
                    } footer: {
                        Text("What you paid in for the investments you hold. Only the gain above this is taxed when you sell. Leave blank if unknown and the app assumes no gain, which understates taxes.")
                    }
                }

                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Stocks")
                            Spacer()
                            Text("\(Int(stockPercent))% stocks · \(100 - Int(stockPercent))% bonds")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Color.ink)
                        }
                        Slider(value: $stockPercent, in: 0...100, step: 5).tint(.retirement)
                    }
                } header: {
                    Text("Investment mix")
                } footer: {
                    Text("Used to blend the stock and bond return assumptions for this account. Cash and other holdings are treated as bonds.")
                }
            }
            .alfiebitListStyle()
            .navigationTitle(account == nil ? "New Account" : "Edit Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || Double(balanceText) == nil)
                }
            }
            .onAppear {
                guard let account else { return }
                name = account.name
                type = account.type
                ownerOrder = account.ownerOrder
                balanceText = String(format: "%.2f", account.balance)
                employeeText = account.monthlyEmployeeContribution > 0 ? String(format: "%.2f", account.monthlyEmployeeContribution) : ""
                employerText = account.monthlyEmployerContribution > 0 ? String(format: "%.2f", account.monthlyEmployerContribution) : ""
                stockPercent = account.stockAllocationPercent
                costBasisText = account.costBasis.map { String(format: "%.2f", $0) } ?? ""
            }
            .onChange(of: type) { _, newType in
                if account == nil, name.isEmpty || RetirementAccountType.allCases.contains(where: { $0.rawValue == name }) {
                    name = newType.rawValue
                }
            }
        }
    }

    private func save() {
        guard let balance = Double(balanceText) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if let account {
            account.name = trimmed
            account.type = type
            account.ownerOrder = ownerOrder
            account.monthlyEmployeeContribution = Double(employeeText) ?? 0
            account.monthlyEmployerContribution = type.bucket == .taxable ? 0 : (Double(employerText) ?? 0)
            account.stockAllocationPercent = stockPercent
            account.costBasis = type.bucket == .taxable ? Double(costBasisText) : nil
            if account.balance != balance || account.balanceUpdatedAt == nil {
                account.updateBalance(balance)
            } else {
                account.confirmBalance()
            }
        } else {
            let new = RetirementAccount(name: trimmed, type: type, balance: balance, ownerOrder: ownerOrder)
            new.monthlyEmployeeContribution = Double(employeeText) ?? 0
            new.monthlyEmployerContribution = type.bucket == .taxable ? 0 : (Double(employerText) ?? 0)
            new.stockAllocationPercent = stockPercent
            new.costBasis = type.bucket == .taxable ? Double(costBasisText) : nil
            modelContext.insert(new)
        }
        try? modelContext.save()
        dismiss()
    }
}

// MARK: - Quick update

/// One screen to review every balance. Saving confirms all of them as current, whether or not
/// the number changed.
struct QuickUpdateBalancesView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let accounts: [RetirementAccount]

    @State private var texts: [PersistentIdentifier: String] = [:]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(accounts) { account in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(account.name).font(.rowTitle)
                                FreshnessBadge(account: account)
                            }
                            Spacer()
                            CurrencyTextField(
                                placeholder: "0",
                                text: Binding(
                                    get: { texts[account.persistentModelID] ?? "" },
                                    set: { texts[account.persistentModelID] = $0 }
                                )
                            )
                            .frame(maxWidth: 140)
                        }
                    }
                } footer: {
                    Text("Check each balance against your latest statement. Saving marks all of them as up to date.")
                }
            }
            .alfiebitListStyle()
            .navigationTitle("Update balances")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(accounts.contains { Double(texts[$0.persistentModelID] ?? "") == nil })
                }
            }
            .onAppear {
                for account in accounts where texts[account.persistentModelID] == nil {
                    texts[account.persistentModelID] = String(format: "%.2f", account.balance)
                }
            }
        }
    }

    private func save() {
        for account in accounts {
            if let value = Double(texts[account.persistentModelID] ?? "") {
                account.updateBalance(value)
            }
        }
        try? modelContext.save()
        dismiss()
    }
}
