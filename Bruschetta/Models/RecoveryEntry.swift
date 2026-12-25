import Foundation
import SwiftData
import SwiftUI

/// The recovery habits Alfiebit tracks alongside training.
enum RecoveryKind: String, CaseIterable, Identifiable {
    case sleep, sauna, coldPlunge

    var id: String { rawValue }

    var label: String {
        switch self {
        case .sleep: return "Sleep"
        case .sauna: return "Sauna"
        case .coldPlunge: return "Cold plunge"
        }
    }

    var symbol: String {
        switch self {
        case .sleep: return "moon.zzz.fill"
        case .sauna: return "flame.fill"
        case .coldPlunge: return "snowflake"
        }
    }

    var color: Color {
        switch self {
        case .sleep: return Color(hex: "#7B6CD9")
        case .sauna: return Color(hex: "#E8892B")
        case .coldPlunge: return Color(hex: "#2BA3C7")
        }
    }
}

/// One logged recovery block: a sauna session, a cold plunge, or a night of sleep entered by hand.
/// Sleep entries are dated by the day you woke up. Apple Health sleep is read live and never
/// stored here; on days Health has sleep, it wins over a manual entry.
@Model
final class RecoveryEntry {
    var date: Date = Date()
    var kindRaw: String = RecoveryKind.sauna.rawValue
    var minutes: Double = 0

    init(kind: RecoveryKind, date: Date = Date(), minutes: Double) {
        self.kindRaw = kind.rawValue
        self.date = date
        self.minutes = minutes
    }

    var kind: RecoveryKind {
        get { RecoveryKind(rawValue: kindRaw) ?? .sauna }
        set { kindRaw = newValue.rawValue }
    }
}
