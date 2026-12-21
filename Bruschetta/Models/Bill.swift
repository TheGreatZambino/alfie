import Foundation
import SwiftData

enum BillFrequency: String, Codable, CaseIterable {
    case monthly = "Monthly"
    case annual = "Annual"
}

@Model
final class Bill {
    var name: String = ""
    var amount: Double = 0
    var allocationAmount: Double = 0
    var dueDay: Int = 1
    var category: Category?
    var isActive: Bool = true
    var notes: String?
    var frequencyRaw: String = BillFrequency.monthly.rawValue
    /// Month (1-12) an annual bill is due; ignored for monthly bills.
    var dueMonth: Int = 1

    var frequency: BillFrequency {
        get { BillFrequency(rawValue: frequencyRaw) ?? .monthly }
        set { frequencyRaw = newValue.rawValue }
    }

    /// The bill's cost spread over a month, so annual bills don't inflate monthly totals.
    var monthlyAmount: Double {
        frequency == .annual ? amount / 12 : amount
    }

    func isDue(in period: PayPeriod) -> Bool {
        switch frequency {
        case .monthly: return period.contains(day: dueDay)
        case .annual: return annualDueDate(in: period) != nil
        }
    }

    /// The date an annual bill falls due within `period`, if it does. Days past the end of the
    /// month (e.g. Feb 29 in a common year) fall on the month's last day.
    func annualDueDate(in period: PayPeriod) -> Date? {
        let calendar = Calendar.current
        let years = [period.start, period.end].map { calendar.component(.year, from: $0) }
        for year in years {
            guard let monthStart = calendar.date(from: DateComponents(year: year, month: dueMonth, day: 1)),
                  let days = calendar.range(of: .day, in: .month, for: monthStart)?.count,
                  let date = calendar.date(byAdding: .day, value: min(dueDay, days) - 1, to: monthStart)
            else { continue }
            if date >= period.start && date <= period.end { return date }
        }
        return nil
    }

    /// What to set aside each paycheck by default.
    static func suggestedAllocation(amount: Double, frequency: BillFrequency, cadence: PayCadence?) -> Double {
        guard frequency == .annual else { return amount }
        let paychecks: Double
        switch cadence {
        case .weekly: paychecks = 52
        case .biweekly: paychecks = 26
        case .semiMonthly: paychecks = 24
        case .monthly, nil: paychecks = 12
        }
        return (amount / paychecks * 100).rounded(.up) / 100
    }

    init(name: String, amount: Double, allocationAmount: Double? = nil, dueDay: Int, category: Category? = nil, isActive: Bool = true, notes: String? = nil, frequency: BillFrequency = .monthly, dueMonth: Int = 1) {
        self.name = name
        self.amount = amount
        self.allocationAmount = allocationAmount ?? amount
        self.dueDay = dueDay
        self.category = category
        self.isActive = isActive
        self.notes = notes
        self.frequencyRaw = frequency.rawValue
        self.dueMonth = dueMonth
    }
}
