import Foundation
import SwiftData

/// One logged body-weight reading, in pounds.
@Model
final class WeightEntry {
    var date: Date = Date()
    var pounds: Double = 0

    init(date: Date = Date(), pounds: Double) {
        self.date = date
        self.pounds = pounds
    }
}
