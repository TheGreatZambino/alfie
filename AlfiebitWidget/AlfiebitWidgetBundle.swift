import WidgetKit
import SwiftUI

@main
struct AlfiebitWidgetBundle: WidgetBundle {
    var body: some Widget {
        AlfiebitWidget()
        AlfiebitHomeWidget()
        WorkoutLiveActivity()
    }
}
