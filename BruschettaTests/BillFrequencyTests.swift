import Foundation
import Testing
@testable import Bruschetta

struct BillFrequencyTests {
    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day))!
    }

    @Test func annualBillIsDueOnlyInItsMonth() {
        let bill = Bill(name: "Insurance", amount: 600, dueDay: 5, frequency: .annual, dueMonth: 1)
        // Period spanning a year boundary.
        #expect(bill.annualDueDate(in: PayPeriod(start: date(2026, 12, 28), end: date(2027, 1, 10))) == date(2027, 1, 5))
        #expect(!bill.isDue(in: PayPeriod(start: date(2027, 2, 1), end: date(2027, 2, 14))))
    }

    @Test func annualDayPastMonthEndUsesLastDay() {
        let bill = Bill(name: "Dues", amount: 100, dueDay: 31, frequency: .annual, dueMonth: 2)
        #expect(bill.annualDueDate(in: PayPeriod(start: date(2027, 2, 20), end: date(2027, 3, 5))) == date(2027, 2, 28))
    }

    @Test func annualAllocationIsSpreadAcrossPaychecks() {
        #expect(Bill.suggestedAllocation(amount: 260, frequency: .annual, cadence: .biweekly) == 10)
        #expect(Bill.suggestedAllocation(amount: 260, frequency: .monthly, cadence: .biweekly) == 260)
        #expect(Bill(name: "A", amount: 120, dueDay: 1, frequency: .annual).monthlyAmount == 10)
    }
}
