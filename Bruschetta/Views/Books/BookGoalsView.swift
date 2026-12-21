import SwiftUI

/// Set the yearly and monthly book goals and the daily reading time.
struct BookGoalsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(BookGoalKeys.yearly) private var yearly = 0
    @AppStorage(BookGoalKeys.monthly) private var monthly = 0
    @AppStorage(BookGoalKeys.dailyMinutes) private var dailyMinutes = 0

    var body: some View {
        NavigationStack {
            Form {
                Section("Books") {
                    Stepper(yearly == 0 ? "Yearly goal: none" : "Yearly goal: \(yearly) books", value: $yearly, in: 0...365)
                    Stepper(monthly == 0 ? "Monthly goal: none" : "Monthly goal: \(monthly) books", value: $monthly, in: 0...31)
                }
                Section {
                    Stepper(dailyMinutes == 0 ? "Daily goal: none" : "Daily goal: \(dailyMinutes) minutes", value: $dailyMinutes, in: 0...480, step: 5)
                } header: {
                    Text("Time")
                } footer: {
                    Text("Goals only track progress. Missing one never breaks your streak.")
                }
            }
            .navigationTitle("Reading goals")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .tint(.books)
    }
}
