import SwiftUI

struct TransactionRowView: View {
    let transaction: Transaction

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(transaction.isIncome ? Color.green : Color(hex: transaction.category?.colorHex ?? "#9E9E9E"))
                    .frame(width: 40, height: 40)
                Image(systemName: transaction.isIncome ? "arrow.down.left" : (transaction.category?.icon ?? "questionmark"))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(transaction.isIncome ? "Income" : (transaction.category?.name ?? "Uncategorized"))
                        .font(.body)
                    if !(transaction.shoppingItems ?? []).isEmpty {
                        Image(systemName: "cart.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    if transaction.receiptImageData != nil {
                        Image(systemName: "camera.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                if let note = transaction.note, !note.isEmpty {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            (Text(transaction.isIncome ? "+" : "") + Text(transaction.amount, format: .currency(code: "USD")))
                .font(.body.weight(.medium))
                .foregroundStyle(transaction.isIncome ? Color.green : Color.primary)
        }
        .padding(.vertical, 4)
    }
}
