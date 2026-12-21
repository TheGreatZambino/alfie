import SwiftUI

/// Take-home pay estimator for a current salary, with an optional "new salary" to see what a
/// raise actually nets after taxes, insurance and retirement contributions.
struct SalaryCalculatorView: View {
    @AppStorage("salaryCalc.current") private var currentText = ""
    @AppStorage("salaryCalc.new") private var newText = ""
    @AppStorage("salaryCalc.cadence") private var cadenceRaw = PayCadence.biweekly.rawValue
    @AppStorage("salaryCalc.state") private var stateRaw = USState.california.rawValue
    @AppStorage("salaryCalc.filing") private var filingRaw = SalaryFilingStatus.single.rawValue
    @AppStorage("salaryCalc.insurance") private var insuranceText = ""
    @AppStorage("salaryCalc.hsa") private var hsaText = ""
    @AppStorage("salaryCalc.trad") private var tradText = ""
    @AppStorage("salaryCalc.roth") private var rothText = ""
    @AppStorage("salaryCalc.matchRate") private var matchRateText = ""
    @AppStorage("salaryCalc.matchCap") private var matchCapText = ""

    private var cadence: PayCadence { PayCadence(rawValue: cadenceRaw) ?? .biweekly }
    private var state: USState { USState(rawValue: stateRaw) ?? .california }
    private var filing: SalaryFilingStatus { SalaryFilingStatus(rawValue: filingRaw) ?? .single }

    private func number(_ text: String) -> Double {
        Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    private func inputs(salary: Double) -> SalaryInputs {
        SalaryInputs(
            annualSalary: salary, cadence: cadence, state: state, filingStatus: filing,
            insurancePerPaycheck: number(insuranceText), hsaPerPaycheck: number(hsaText),
            traditional401kPercent: number(tradText), roth401kPercent: number(rothText),
            matchRatePercent: number(matchRateText), matchCapPercent: number(matchCapText)
        )
    }

    private var current: SalaryResult? {
        let s = number(currentText)
        return s > 0 ? SalaryCalculator.calculate(inputs(salary: s)) : nil
    }

    private var proposed: SalaryResult? {
        let s = number(newText)
        return s > 0 ? SalaryCalculator.calculate(inputs(salary: s)) : nil
    }

    var body: some View {
        Form {
            Section {
                CurrencyTextField(placeholder: "Current annual salary", text: $currentText)
            } header: {
                Text("Current salary")
            }

            Section {
                CurrencyTextField(placeholder: "New annual salary", text: $newText)
            } header: {
                Text("New salary or raise (optional)")
            } footer: {
                Text("Enter an offer or raise to see exactly what you'd take home from it.")
            }

            Section("Pay & location") {
                Picker("Pay frequency", selection: $cadenceRaw) {
                    ForEach(PayCadence.allCases, id: \.rawValue) { Text($0.displayName).tag($0.rawValue) }
                }
                Picker("State", selection: $stateRaw) {
                    ForEach(USState.allCases) { Text($0.rawValue).tag($0.rawValue) }
                }
                Picker("Filing status", selection: $filingRaw) {
                    ForEach(SalaryFilingStatus.allCases) { Text($0.rawValue).tag($0.rawValue) }
                }
            }

            Section {
                HStack {
                    Text("Medical, dental & vision")
                    Spacer()
                    perPaycheckField($insuranceText)
                }
                HStack {
                    Text("HSA / FSA")
                    Spacer()
                    perPaycheckField($hsaText)
                }
            } header: {
                Text("Deductions per paycheck")
            } footer: {
                Text("Your share of premiums, taken before income and payroll taxes.")
            }

            Section {
                percentRow("Traditional 401(k)", $tradText)
                percentRow("Roth 401(k)", $rothText)
                percentRow("Employer matches", $matchRateText, suffix: "% of what you put in")
                percentRow("…on up to", $matchCapText, suffix: "% of salary")
            } header: {
                Text("Retirement")
            } footer: {
                Text("Traditional contributions lower your income tax now. Roth contributions don't, but grow tax-free. Both are capped at the \(SalaryCalculator.k401Limit.formatted(.currency(code: "USD").precision(.fractionLength(0)))) yearly limit.")
            }

            if let current {
                resultSection(title: proposed == nil ? "Your take-home" : "Current take-home", result: current)
            }

            if let proposed {
                resultSection(title: "New take-home", result: proposed)
                if let current { raiseSection(from: current, to: proposed) }
            }

            Section {
                Text("Estimates use 2026 federal tax rules and simplified state brackets. They don't include city or local taxes, state disability or family-leave payroll taxes, or credits. Your paystub is the final word.")
                    .font(.footnote)
                    .foregroundStyle(Color.inkTertiary)
            }
        }
        .alfieListStyle()
        .navigationTitle("Salary Calculator")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: - Pieces

    private func perPaycheckField(_ text: Binding<String>) -> some View {
        HStack(spacing: 2) {
            Text("$").foregroundStyle(.secondary)
            TextField("0", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 80)
        }
    }

    private func percentRow(_ title: String, _ text: Binding<String>, suffix: String = "% of salary") -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 50)
            Text(suffix)
                .font(.footnote)
                .foregroundStyle(Color.inkTertiary)
        }
    }

    private func resultSection(title: String, result: SalaryResult) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 2) {
                Text(money(result.netPerPaycheck))
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.money)
                Text("per \(payLabel) paycheck · \(money(result.netPerMonth))/mo · \(money(result.net))/yr")
                    .font(.footnote)
                    .foregroundStyle(Color.inkSecondary)
            }
            .padding(.vertical, 4)

            row("Gross pay", result.gross)
            row("Federal income tax", -result.federalTax)
            row("\(state.rawValue) income tax", -result.stateTax)
            row("Social Security", -result.socialSecurity)
            row("Medicare", -result.medicare)
            if result.insurance > 0 { row("Medical, dental & vision", -result.insurance) }
            if result.hsa > 0 { row("HSA / FSA", -result.hsa) }
            if result.traditional401k > 0 { row("Traditional 401(k)", -result.traditional401k) }
            if result.roth401k > 0 { row("Roth 401(k)", -result.roth401k) }
            row("Take-home", result.net, bold: true)

            HStack {
                Text("Effective tax rate").foregroundStyle(Color.inkSecondary)
                Spacer()
                Text(result.effectiveTaxRate.formatted(.percent.precision(.fractionLength(1))))
                    .fontWeight(.semibold)
            }
            if result.totalRetirementSaved > 0 {
                HStack {
                    Text("Saved for retirement\(result.employerMatch > 0 ? " (with match)" : "")")
                        .foregroundStyle(Color.inkSecondary)
                    Spacer()
                    Text("\(money(result.totalRetirementSaved))/yr").fontWeight(.semibold)
                }
            }
        } header: {
            Text(title)
        }
    }

    private func raiseSection(from old: SalaryResult, to new: SalaryResult) -> some View {
        let grossDiff = new.gross - old.gross
        let netDiff = new.net - old.net
        let kept = grossDiff != 0 ? netDiff / grossDiff : 0
        return Section {
            row("Raise (gross)", grossDiff, signed: true)
            row("Extra take-home per paycheck", new.netPerPaycheck - old.netPerPaycheck, signed: true, bold: true)
            row("Extra take-home per month", new.netPerMonth - old.netPerMonth, signed: true)
            row("Extra take-home per year", netDiff, signed: true)
            if grossDiff != 0 {
                HStack {
                    Text("You keep").foregroundStyle(Color.inkSecondary)
                    Spacer()
                    Text("\(kept.formatted(.percent.precision(.fractionLength(0)))) of the raise")
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.money)
                }
                HStack {
                    Text("Taxes on the raise").foregroundStyle(Color.inkSecondary)
                    Spacer()
                    Text(money(new.totalTax - old.totalTax)).fontWeight(.semibold)
                }
            }
        } header: {
            Text("What the raise nets you")
        }
    }

    private func row(_ title: String, _ value: Double, signed: Bool = false, bold: Bool = false) -> some View {
        HStack {
            Text(title).foregroundStyle(bold ? Color.ink : Color.inkSecondary)
            Spacer()
            Text(signed && value > 0 ? "+" + money(value) : money(value))
                .fontWeight(bold ? .bold : .semibold)
                .foregroundStyle(Color.ink)
        }
    }

    private var payLabel: String {
        switch cadence {
        case .weekly: return "weekly"
        case .biweekly: return "bi-weekly"
        case .semiMonthly: return "semi-monthly"
        case .monthly: return "monthly"
        }
    }

    private func money(_ value: Double) -> String {
        value.formatted(.currency(code: "USD").precision(.fractionLength(0)))
    }
}
