import Foundation
import SwiftData

@Model
final class Transaction {
    var amount: Double = 0
    var date: Date = Date()
    var note: String?
    /// True for money received (e.g. per diem reimbursement) rather than spent. Adds to the available balance.
    var isIncome: Bool = false
    var category: Category?
    @Attribute(.externalStorage) var receiptImageData: Data?
    /// Shopping-list items this expense paid for.
    @Relationship(deleteRule: .nullify, inverse: \ShoppingItem.transaction)
    var shoppingItems: [ShoppingItem]? = []

    init(amount: Double, date: Date, note: String? = nil, category: Category? = nil, receiptImageData: Data? = nil, isIncome: Bool = false) {
        self.isIncome = isIncome
        self.amount = amount
        self.date = date
        self.note = note
        self.category = category
        self.receiptImageData = receiptImageData
    }

    /// Amount's effect on spending: positive for expenses, negative for income.
    var signedAmount: Double { isIncome ? -amount : amount }
}
