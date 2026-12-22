import SwiftUI

/// Set the yearly and monthly books-read goals.
struct BookGoalsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(BookGoalKeys.yearly) private var yearly = 0
    @AppStorage(BookGoalKeys.monthly) private var monthly = 0

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper(yearly == 0 ? "Yearly goal: none" : "Yearly goal: \(yearly) books", value: $yearly, in: 0...365)
                    Stepper(monthly == 0 ? "Monthly goal: none" : "Monthly goal: \(monthly) books", value: $monthly, in: 0...31)
                } header: {
                    Text("Books read")
                } footer: {
                    Text("Goals count books you finish. They only track progress.")
                }
            }
            .navigationTitle("Reading goals")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .tint(.books)
    }
}
