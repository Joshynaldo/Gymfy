import SwiftUI
import WidgetKit

/// The widget extension: only the Live Activity, no home screen widgets.
@main
struct GymfyLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        WorkoutLiveActivity()
    }
}
