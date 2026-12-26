import Foundation

/// Builds a CSV export of everything the user has tracked, one file per pillar
/// (Finances, Workouts, Nutrition) so the share sheet presents them as separate
/// "tabs" without needing a spreadsheet library. Each file is written to a temporary
/// directory and the caller is responsible for presenting/cleaning them up.
enum DataExportService {
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()

    static func exportAll(
        transactions: [Transaction],
        bills: [Bill],
        income: Income?,
        savingsAccounts: [SavingsAccount],
        retirementAccounts: [RetirementAccount] = [],
        retirementPlan: RetirementPlan? = nil,
        planPeople: [PlanPerson] = [],
        workoutSessions: [WorkoutSession],
        nutritionEntries: [NutritionEntry],
        waterEntries: [WaterEntry],
        books: [Book] = [],
        restaurants: [Restaurant] = []
    ) -> [URL] {
        var files: [(name: String, contents: String)] = [
            ("Finances.csv", financesCSV(transactions: transactions, bills: bills, income: income, savingsAccounts: savingsAccounts, retirementAccounts: retirementAccounts)),
            ("Workouts.csv", workoutsCSV(sessions: workoutSessions)),
            ("Nutrition.csv", nutritionCSV(entries: nutritionEntries, waterEntries: waterEntries))
        ]
        if let retirementPlan, retirementPlan.isSetupComplete {
            files.append(("Retirement.csv", retirementCSV(plan: retirementPlan, people: planPeople, accounts: retirementAccounts)))
        }

        if !books.isEmpty {
            files.append(("Books.csv", booksCSV(books: books)))
        }

        if !restaurants.isEmpty {
            files.append(("Restaurants.csv", restaurantsCSV(restaurants: restaurants)))
        }

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("AlfiebitExport-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        return files.compactMap { file in
            let url = directory.appendingPathComponent(file.name)
            do {
                try file.contents.write(to: url, atomically: true, encoding: .utf8)
                return url
            } catch {
                return nil
            }
        }
    }

    // MARK: - Books

    /// Three sections in one file: the library, every read (re-reads and formats included), and
    /// every logged reading session.
    static func booksCSV(books: [Book]) -> String {
        let sorted = books.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        var csv = "Books\n"
        csv += csvRow(["Title", "Author", "Series", "Series Number", "Pages", "Audio Minutes", "Year Published", "ISBN",
                       "Genres", "Favorite", "Status", "Rating", "Want To Read", "Recommended By", "Notes", "Date Added"])
        for book in sorted {
            csv += csvRow([
                book.title,
                book.author,
                book.seriesName,
                book.seriesNumber.map { $0.formatted(.number.precision(.fractionLength(0...1)).grouping(.never)) } ?? "",
                book.pageCount > 0 ? String(book.pageCount) : "",
                book.audioMinutes > 0 ? String(book.audioMinutes) : "",
                book.publicationYear > 0 ? String(book.publicationYear) : "",
                book.isbn,
                book.genres.joined(separator: "; "),
                book.isFavorite ? "Yes" : "No",
                book.status.displayName,
                book.halfStarRating > 0 ? String(book.rating) : "",
                book.onWantToRead ? "Yes" : "No",
                book.recommendedBy,
                book.notes,
                dateFormatter.string(from: book.dateAdded)
            ])
        }

        csv += "\nReads\n"
        csv += csvRow(["Title", "Author", "Status", "Format", "Started", "Finished", "Finish Date Precision", "Rating", "Current Page"])
        for book in sorted {
            for read in book.sortedReads.reversed() {
                csv += csvRow([
                    book.title,
                    book.author,
                    read.status.displayName,
                    read.format.displayName,
                    read.startDate.map { dateFormatter.string(from: $0) } ?? "",
                    read.finishDate.map { dateFormatter.string(from: $0) } ?? "",
                    read.finishDate == nil ? "" : read.finishPrecision.rawValue,
                    read.halfStarRating > 0 ? String(Double(read.halfStarRating) / 2) : "",
                    String(read.currentPage)
                ])
            }
        }

        csv += "\nSessions\n"
        csv += csvRow(["Title", "Author", "Date", "Minutes", "Pages"])
        let sessions = sorted.flatMap { book in (book.sessions ?? []).map { (book, $0) } }
            .sorted { $0.1.date < $1.1.date }
        for (book, session) in sessions {
            csv += csvRow([book.title, book.author, dateFormatter.string(from: session.date),
                           String(session.minutes), String(session.pagesRead)])
        }
        return csv
    }

    // MARK: - Restaurants

    static func restaurantsCSV(restaurants: [Restaurant]) -> String {
        var csv = "Restaurants\n"
        csv += csvRow(["Name", "Address", "Phone", "Website", "Categories", "Favorite", "Rating", "Notes", "Latitude", "Longitude", "Date Added"])
        for place in restaurants.sorted(by: { $0.name.localizedStandardCompare($1.name) == .orderedAscending }) {
            csv += csvRow([
                place.name,
                place.address,
                place.phoneNumber,
                place.websiteURLString,
                RecipeCategory.allCases.filter(place.categories.contains).map(\.rawValue).joined(separator: "; "),
                place.isFavorite ? "Yes" : "No",
                place.rating > 0 ? String(place.rating) : "",
                place.notes,
                place.hasCoordinate ? String(place.latitude) : "",
                place.hasCoordinate ? String(place.longitude) : "",
                dateFormatter.string(from: place.createdAt)
            ])
        }
        return csv
    }

    // MARK: - Finances

    private static func financesCSV(transactions: [Transaction], bills: [Bill], income: Income?, savingsAccounts: [SavingsAccount], retirementAccounts: [RetirementAccount]) -> String {
        var csv = ""

        csv += "Transactions\n"
        csv += csvRow(["Date", "Amount", "Type", "Category", "Note"])
        for transaction in transactions.sorted(by: { $0.date < $1.date }) {
            csv += csvRow([
                dateFormatter.string(from: transaction.date),
                amountString(transaction.amount),
                transaction.isIncome ? "Income" : "Expense",
                transaction.category?.name ?? "",
                transaction.note ?? ""
            ])
        }

        csv += "\n"
        csv += "Bills\n"
        csv += csvRow(["Name", "Amount", "Allocation", "Due Day", "Category", "Active", "Notes", "Frequency", "Due Month"])
        for bill in bills.sorted(by: { $0.name < $1.name }) {
            csv += csvRow([
                bill.name,
                amountString(bill.amount),
                amountString(bill.allocationAmount),
                String(bill.dueDay),
                bill.category?.name ?? "",
                bill.isActive ? "Yes" : "No",
                bill.notes ?? "",
                bill.frequency.rawValue,
                bill.frequency == .annual ? String(bill.dueMonth) : ""
            ])
        }

        csv += "\n"
        csv += "Income\n"
        csv += csvRow(["Amount", "Cadence", "Next Pay Date"])
        if let income {
            csv += csvRow([
                amountString(income.amount),
                income.cadence.displayName,
                dateFormatter.string(from: income.nextPayDate)
            ])
        }

        csv += "\n"
        csv += "Savings & Investments\n"
        csv += csvRow(["Name", "Balance", "Allocation Per Paycheck", "Last Reconciled"])
        for account in savingsAccounts.sorted(by: { $0.name < $1.name }) {
            csv += csvRow([
                account.name,
                amountString(account.balance),
                amountString(account.allocationPerPaycheck),
                account.lastReconciledPeriodEnd.map(dateFormatter.string) ?? ""
            ])
        }

        csv += "\n"
        csv += "Retirement Accounts\n"
        csv += csvRow(["Name", "Type", "Balance"])
        for account in retirementAccounts.sorted(by: { $0.name < $1.name }) {
            csv += csvRow([account.name, account.type.rawValue, amountString(account.balance)])
        }

        return csv
    }

    // MARK: - Retirement

    private static func retirementCSV(plan: RetirementPlan, people: [PlanPerson], accounts: [RetirementAccount]) -> String {
        var csv = "Retirement Plan\n"
        csv += csvRow(["Filing Status", "Target Mode", "Target Percent of Gross", "Target Dollars per Year", "Stock Real Return %", "Bond Real Return %", "Plan To Age", "State Tax %"])
        csv += csvRow([
            plan.isCouple ? "Married filing jointly" : "Single",
            plan.targetMode.rawValue,
            amountString(plan.targetPercent),
            amountString(plan.targetDollars),
            amountString(plan.stockRealReturnPercent),
            amountString(plan.bondRealReturnPercent),
            String(plan.planToAge),
            amountString(plan.stateTaxRatePercent)
        ])

        csv += "\nPeople\n"
        csv += csvRow(["Name", "Birth Date", "Gross Annual Income", "Retirement Age", "Social Security Monthly At FRA", "Claiming Age"])
        for person in people.sorted(by: { $0.order < $1.order }) {
            csv += csvRow([
                person.name,
                dateFormatter.string(from: person.birthDate),
                amountString(person.grossAnnualIncome),
                String(person.retirementAge),
                amountString(person.socialSecurityMonthlyAtFRA),
                String(person.claimingAge)
            ])
        }

        csv += "\nAccounts\n"
        csv += csvRow(["Name", "Type", "Tax Bucket", "Owner", "Balance", "Balance Last Updated", "Monthly Employee Contribution", "Monthly Employer Contribution", "Stock Allocation %", "Cost Basis"])
        for account in accounts.sorted(by: { $0.name < $1.name }) {
            csv += csvRow([
                account.name,
                account.type.rawValue,
                account.bucket.title,
                String(account.ownerOrder + 1),
                amountString(account.balance),
                account.balanceUpdatedAt.map(dateFormatter.string) ?? "",
                amountString(account.monthlyEmployeeContribution),
                amountString(account.monthlyEmployerContribution),
                amountString(account.stockAllocationPercent),
                account.costBasis.map { amountString($0) } ?? ""
            ])
        }
        return csv
    }

    // MARK: - Workouts

    private static func workoutsCSV(sessions: [WorkoutSession]) -> String {
        var csv = ""

        csv += "Workout Sessions\n"
        csv += csvRow(["Date", "Name", "Template", "Duration (min)", "Exercises", "Total Volume", "PRs", "Avg RPE"])
        for session in sessions.sorted(by: { $0.date < $1.date }) {
            csv += csvRow([
                dateFormatter.string(from: session.date),
                session.name,
                session.templateName ?? "",
                String(session.durationMinutes),
                String(session.exerciseCount),
                amountString(session.totalVolume),
                String(session.prCount),
                session.averageRPE.map { String(format: "%.1f", $0) } ?? ""
            ])
        }

        csv += "\n"
        csv += "Logged Sets\n"
        csv += csvRow(["Date", "Session", "Exercise", "Set #", "Weight", "Reps", "Duration (sec)", "PR", "RPE"])
        for session in sessions.sorted(by: { $0.date < $1.date }) {
            for set in (session.sets ?? []).sorted(by: { $0.setNumber < $1.setNumber }) {
                csv += csvRow([
                    dateFormatter.string(from: session.date),
                    session.name,
                    set.exercise?.name ?? "",
                    String(set.setNumber),
                    amountString(set.weight),
                    String(set.reps),
                    String(set.durationSeconds),
                    set.isPR ? "Yes" : "No",
                    set.rpe > 0 ? String(set.rpe) : ""
                ])
            }
        }

        return csv
    }

    // MARK: - Nutrition

    private static func nutritionCSV(entries: [NutritionEntry], waterEntries: [WaterEntry]) -> String {
        var csv = ""

        csv += "Nutrition Entries\n"
        csv += csvRow(["Date", "Meal", "Food", "Brand", "Quantity", "Calories", "Protein (g)", "Carbs (g)", "Fat (g)"])
        for entry in entries.sorted(by: { $0.date < $1.date }) {
            csv += csvRow([
                dateFormatter.string(from: entry.date),
                entry.mealType.displayName,
                entry.foodItem?.name ?? "",
                entry.foodItem?.brand ?? "",
                amountString(entry.quantity),
                amountString(entry.calories),
                amountString(entry.proteinGrams),
                amountString(entry.carbsGrams),
                amountString(entry.fatGrams)
            ])
        }

        csv += "\n"
        csv += "Water Entries\n"
        csv += csvRow(["Date", "Ounces"])
        for entry in waterEntries.sorted(by: { $0.date < $1.date }) {
            csv += csvRow([
                dateFormatter.string(from: entry.date),
                amountString(entry.ounces)
            ])
        }

        return csv
    }

    // MARK: - Helpers

    private static func amountString(_ value: Double) -> String {
        String(format: "%.2f", value)
    }

    static func csvRow(_ fields: [String]) -> String {
        fields.map(csvEscape).joined(separator: ",") + "\n"
    }

    nonisolated private static func csvEscape(_ field: String) -> String {
        guard field.contains(",") || field.contains("\"") || field.contains("\n") else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
