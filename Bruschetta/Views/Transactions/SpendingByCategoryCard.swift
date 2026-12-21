import SwiftUI
import Charts

struct SpendingByCategoryCard: View {
    var title = "Spending by Category"
    let items: [(category: Category, amount: Double)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)

            if items.isEmpty {
                Text("No spending recorded.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                let maxAmount = max(items.map(\.amount).max() ?? 1, 1)
                VStack(spacing: 10) {
                    ForEach(items, id: \.category.name) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.category.name)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 8) {
                                GeometryReader { geo in
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(Color(hex: item.category.colorHex))
                                        .frame(width: max(3, geo.size.width * item.amount / maxAmount))
                                }
                                .frame(height: 14)
                                Text(item.amount, format: .currency(code: "USD"))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .fixedSize()
                            }
                        }
                    }
                }
            }
        }
        .cardStyle()
    }
}
