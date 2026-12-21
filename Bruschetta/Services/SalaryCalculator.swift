import Foundation

// MARK: - Inputs

enum SalaryFilingStatus: String, CaseIterable, Identifiable {
    case single = "Single"
    case married = "Married filing jointly"
    case headOfHousehold = "Head of household"

    var id: String { rawValue }
}

extension PayCadence {
    var periodsPerYear: Int {
        switch self {
        case .weekly: return 52
        case .biweekly: return 26
        case .semiMonthly: return 24
        case .monthly: return 12
        }
    }
}

struct SalaryInputs {
    var annualSalary: Double
    var cadence: PayCadence = .biweekly
    var state: USState = .california
    var filingStatus: SalaryFilingStatus = .single
    /// Medical + dental + vision premiums taken from each paycheck, pre-tax.
    var insurancePerPaycheck: Double = 0
    /// HSA/FSA contributions per paycheck, pre-tax (also skips payroll tax).
    var hsaPerPaycheck: Double = 0
    /// Share of salary going to a traditional (pre-tax) 401(k)/403(b).
    var traditional401kPercent: Double = 0
    /// Share of salary going to a Roth 401(k): taxed now, not deducted.
    var roth401kPercent: Double = 0
    /// Employer match: matches `matchRatePercent` of what you contribute, on up to `matchCapPercent` of salary.
    var matchRatePercent: Double = 0
    var matchCapPercent: Double = 0
}

// MARK: - Result

struct SalaryResult {
    var gross: Double
    var periodsPerYear: Int
    var insurance: Double
    var hsa: Double
    var traditional401k: Double
    var roth401k: Double
    var federalTax: Double
    var stateTax: Double
    var socialSecurity: Double
    var medicare: Double
    var employerMatch: Double

    var totalTax: Double { federalTax + stateTax + socialSecurity + medicare }
    var net: Double {
        gross - insurance - hsa - traditional401k - roth401k - totalTax
    }
    var netPerPaycheck: Double { net / Double(periodsPerYear) }
    var netPerMonth: Double { net / 12 }
    var grossPerPaycheck: Double { gross / Double(periodsPerYear) }
    var totalRetirementSaved: Double { traditional401k + roth401k + employerMatch }
    var effectiveTaxRate: Double { gross > 0 ? totalTax / gross : 0 }
}

// MARK: - Calculator

/// Estimates take-home pay from a salary. Uses 2026 federal figures and simplified state brackets,
/// so treat results as a close estimate rather than a payroll-exact number.
enum SalaryCalculator {
    // 2026 federal parameters.
    static let socialSecurityWageBase = 184_500.0
    static let k401Limit = 24_500.0

    private typealias Bracket = (floor: Double, rate: Double)

    private static func federalBrackets(_ status: SalaryFilingStatus) -> [Bracket] {
        switch status {
        case .single:
            return [(0, 0.10), (12_400, 0.12), (50_400, 0.22), (105_700, 0.24), (201_775, 0.32), (256_225, 0.35), (640_600, 0.37)]
        case .married:
            return [(0, 0.10), (24_800, 0.12), (100_800, 0.22), (211_400, 0.24), (403_550, 0.32), (512_450, 0.35), (768_700, 0.37)]
        case .headOfHousehold:
            return [(0, 0.10), (17_700, 0.12), (67_450, 0.22), (105_700, 0.24), (201_750, 0.32), (256_200, 0.35), (640_600, 0.37)]
        }
    }

    private static func standardDeduction(_ status: SalaryFilingStatus) -> Double {
        switch status {
        case .single: return 16_100
        case .married: return 32_200
        case .headOfHousehold: return 24_150
        }
    }

    private static func tax(on income: Double, brackets: [Bracket]) -> Double {
        guard income > 0 else { return 0 }
        var total = 0.0
        for (i, bracket) in brackets.enumerated() {
            let upper = i + 1 < brackets.count ? brackets[i + 1].floor : Double.infinity
            if income > bracket.floor {
                total += (min(income, upper) - bracket.floor) * bracket.rate
            }
        }
        return total
    }

    static func calculate(_ input: SalaryInputs) -> SalaryResult {
        let gross = max(0, input.annualSalary)
        let periods = input.cadence.periodsPerYear
        let insurance = max(0, input.insurancePerPaycheck) * Double(periods)
        let hsa = max(0, input.hsaPerPaycheck) * Double(periods)

        let traditional = min(gross * input.traditional401kPercent / 100, k401Limit)
        let rothRoom = max(0, k401Limit - traditional)
        let roth = min(gross * input.roth401kPercent / 100, rothRoom)

        // Insurance and HSA come out before income tax and payroll tax; 401(k) only before income tax.
        let ficaWages = max(0, gross - insurance - hsa)
        let incomeWages = max(0, ficaWages - traditional)

        let federalTaxable = max(0, incomeWages - standardDeduction(input.filingStatus))
        let federal = tax(on: federalTaxable, brackets: federalBrackets(input.filingStatus))
        let state = input.state.tax(on: incomeWages, married: input.filingStatus == .married)

        let socialSecurity = min(ficaWages, socialSecurityWageBase) * 0.062
        let additionalMedicareThreshold = input.filingStatus == .married ? 250_000.0 : 200_000.0
        let medicare = ficaWages * 0.0145 + max(0, ficaWages - additionalMedicareThreshold) * 0.009

        let matched = min(input.matchCapPercent, (traditional + roth) / max(gross, 1) * 100)
        let match = gross * matched / 100 * input.matchRatePercent / 100

        return SalaryResult(
            gross: gross, periodsPerYear: periods, insurance: insurance, hsa: hsa,
            traditional401k: traditional, roth401k: roth,
            federalTax: federal, stateTax: state, socialSecurity: socialSecurity, medicare: medicare,
            employerMatch: match
        )
    }
}

// MARK: - State income tax

enum USState: String, CaseIterable, Identifiable {
    case alabama = "Alabama", alaska = "Alaska", arizona = "Arizona", arkansas = "Arkansas"
    case california = "California", colorado = "Colorado", connecticut = "Connecticut", delaware = "Delaware"
    case dc = "District of Columbia", florida = "Florida", georgia = "Georgia", hawaii = "Hawaii"
    case idaho = "Idaho", illinois = "Illinois", indiana = "Indiana", iowa = "Iowa"
    case kansas = "Kansas", kentucky = "Kentucky", louisiana = "Louisiana", maine = "Maine"
    case maryland = "Maryland", massachusetts = "Massachusetts", michigan = "Michigan", minnesota = "Minnesota"
    case mississippi = "Mississippi", missouri = "Missouri", montana = "Montana", nebraska = "Nebraska"
    case nevada = "Nevada", newHampshire = "New Hampshire", newJersey = "New Jersey", newMexico = "New Mexico"
    case newYork = "New York", northCarolina = "North Carolina", northDakota = "North Dakota", ohio = "Ohio"
    case oklahoma = "Oklahoma", oregon = "Oregon", pennsylvania = "Pennsylvania", rhodeIsland = "Rhode Island"
    case southCarolina = "South Carolina", southDakota = "South Dakota", tennessee = "Tennessee", texas = "Texas"
    case utah = "Utah", vermont = "Vermont", virginia = "Virginia", washington = "Washington"
    case westVirginia = "West Virginia", wisconsin = "Wisconsin", wyoming = "Wyoming"

    var id: String { rawValue }

    private struct Schedule {
        var deduction: Double
        var brackets: [(floor: Double, rate: Double)]
    }

    private static func flat(_ rate: Double, deduction: Double = 0) -> Schedule {
        Schedule(deduction: deduction, brackets: [(0, rate)])
    }

    /// Simplified single-filer schedule; nil means no tax on wages.
    private var schedule: Schedule? {
        switch self {
        case .alaska, .florida, .nevada, .newHampshire, .southDakota, .tennessee, .texas, .washington, .wyoming:
            return nil
        case .arizona: return Self.flat(0.025, deduction: 15_000)
        case .colorado: return Self.flat(0.044, deduction: 16_100)
        case .georgia: return Self.flat(0.0519, deduction: 12_000)
        case .idaho: return Self.flat(0.053, deduction: 16_100)
        case .illinois: return Self.flat(0.0495, deduction: 2_850)
        case .indiana: return Self.flat(0.03, deduction: 1_000)
        case .iowa: return Self.flat(0.038, deduction: 15_000)
        case .kentucky: return Self.flat(0.035, deduction: 3_360)
        case .louisiana: return Self.flat(0.03, deduction: 12_500)
        case .michigan: return Self.flat(0.0425, deduction: 5_800)
        case .northCarolina: return Self.flat(0.0399, deduction: 12_750)
        case .pennsylvania: return Self.flat(0.0307)
        case .utah: return Self.flat(0.045)
        case .massachusetts: return Schedule(deduction: 0, brackets: [(0, 0.05), (1_083_150, 0.09)])
        case .mississippi: return Schedule(deduction: 0, brackets: [(0, 0), (10_000, 0.04)])
        case .ohio: return Schedule(deduction: 0, brackets: [(0, 0), (26_050, 0.0275)])
        case .northDakota: return Schedule(deduction: 16_100, brackets: [(0, 0), (48_475, 0.0195), (244_825, 0.025)])
        case .alabama: return Schedule(deduction: 3_000, brackets: [(0, 0.02), (500, 0.04), (3_000, 0.05)])
        case .arkansas: return Schedule(deduction: 2_410, brackets: [(0, 0.02), (4_400, 0.039)])
        case .california:
            return Schedule(deduction: 5_540, brackets: [(0, 0.01), (10_756, 0.02), (25_499, 0.04), (40_245, 0.06), (55_866, 0.08), (70_606, 0.093), (360_659, 0.103), (432_787, 0.113), (721_314, 0.123), (1_000_000, 0.133)])
        case .connecticut:
            return Schedule(deduction: 0, brackets: [(0, 0.02), (10_000, 0.045), (50_000, 0.055), (100_000, 0.06), (200_000, 0.065), (250_000, 0.069), (500_000, 0.0699)])
        case .delaware:
            return Schedule(deduction: 3_250, brackets: [(0, 0), (2_000, 0.022), (5_000, 0.039), (10_000, 0.048), (20_000, 0.052), (25_000, 0.0555), (60_000, 0.066)])
        case .dc:
            return Schedule(deduction: 16_100, brackets: [(0, 0.04), (10_000, 0.06), (40_000, 0.065), (60_000, 0.085), (250_000, 0.0925), (500_000, 0.0975), (1_000_000, 0.1075)])
        case .hawaii:
            return Schedule(deduction: 4_400, brackets: [(0, 0.014), (9_600, 0.032), (14_400, 0.055), (19_200, 0.064), (24_000, 0.068), (36_000, 0.072), (48_000, 0.076), (150_000, 0.079), (175_000, 0.0825), (200_000, 0.09)])
        case .kansas: return Schedule(deduction: 3_605, brackets: [(0, 0.052), (23_000, 0.0558)])
        case .maine: return Schedule(deduction: 15_000, brackets: [(0, 0.058), (27_400, 0.0675), (64_850, 0.0715)])
        case .maryland:
            return Schedule(deduction: 3_350, brackets: [(0, 0.02), (1_000, 0.03), (2_000, 0.04), (3_000, 0.0475), (100_000, 0.05), (125_000, 0.0525), (150_000, 0.055), (250_000, 0.0575)])
        case .minnesota: return Schedule(deduction: 14_950, brackets: [(0, 0.0535), (32_570, 0.068), (106_990, 0.0785), (198_630, 0.0985)])
        case .missouri:
            return Schedule(deduction: 16_100, brackets: [(0, 0), (1_313, 0.02), (2_626, 0.025), (3_939, 0.03), (5_252, 0.035), (6_565, 0.04), (7_878, 0.045), (9_191, 0.047)])
        case .montana: return Schedule(deduction: 15_000, brackets: [(0, 0.047), (21_600, 0.059)])
        case .nebraska: return Schedule(deduction: 8_600, brackets: [(0, 0.0246), (4_030, 0.0351), (24_120, 0.0455)])
        case .newJersey:
            return Schedule(deduction: 0, brackets: [(0, 0.014), (20_000, 0.0175), (35_000, 0.035), (40_000, 0.05525), (75_000, 0.0637), (500_000, 0.0897), (1_000_000, 0.1075)])
        case .newMexico: return Schedule(deduction: 16_100, brackets: [(0, 0.015), (5_500, 0.032), (11_000, 0.043), (16_000, 0.047), (210_000, 0.049)])
        case .newYork:
            return Schedule(deduction: 8_000, brackets: [(0, 0.04), (8_500, 0.045), (11_700, 0.0525), (13_900, 0.055), (80_650, 0.06), (215_400, 0.0685), (1_077_550, 0.0965), (5_000_000, 0.103)])
        case .oklahoma:
            return Schedule(deduction: 6_350, brackets: [(0, 0.0025), (1_000, 0.0075), (2_500, 0.0175), (3_750, 0.0275), (4_900, 0.0375), (7_200, 0.0475)])
        case .oregon: return Schedule(deduction: 2_745, brackets: [(0, 0.0475), (4_400, 0.0675), (11_050, 0.0875), (125_000, 0.099)])
        case .rhodeIsland: return Schedule(deduction: 10_900, brackets: [(0, 0.0375), (79_900, 0.0475), (181_650, 0.0599)])
        case .southCarolina: return Schedule(deduction: 15_000, brackets: [(0, 0), (3_640, 0.03), (18_230, 0.06)])
        case .vermont: return Schedule(deduction: 7_400, brackets: [(0, 0.0335), (47_900, 0.066), (116_000, 0.076), (242_000, 0.0875)])
        case .virginia: return Schedule(deduction: 8_750, brackets: [(0, 0.02), (3_000, 0.03), (5_000, 0.05), (17_000, 0.0575)])
        case .westVirginia: return Schedule(deduction: 0, brackets: [(0, 0.0222), (10_000, 0.0296), (25_000, 0.0333), (40_000, 0.0444), (60_000, 0.0482)])
        case .wisconsin: return Schedule(deduction: 13_230, brackets: [(0, 0.035), (14_680, 0.044), (29_370, 0.053), (323_290, 0.0765)])
        }
    }

    var hasIncomeTax: Bool { schedule != nil }

    /// Estimated state income tax on wages. Married filers get doubled deductions and thresholds.
    func tax(on income: Double, married: Bool) -> Double {
        guard let schedule else { return 0 }
        let scale = married ? 2.0 : 1.0
        let taxable = max(0, income - schedule.deduction * scale)
        var total = 0.0
        let b = schedule.brackets
        for i in b.indices {
            let lower = b[i].floor * scale
            let upper = i + 1 < b.count ? b[i + 1].floor * scale : Double.infinity
            if taxable > lower { total += (min(taxable, upper) - lower) * b[i].rate }
        }
        return total
    }
}
