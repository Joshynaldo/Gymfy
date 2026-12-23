import ActivityKit
import Foundation

// Compiled into BOTH targets: Runner (which starts and updates the Live
// Activity) and GymfyLiveActivity (which draws it). iOS matches the two by
// this type's name and hands the state across as JSON, so they have to be the
// same source file rather than two that look alike.

/// The running workout, as the Live Activity is told about it.
///
/// Same rule as the watch and the Android notification: Dart decides every
/// word (`WorkoutNotificationContent` in workout_notification.dart), this side
/// draws them. Nothing here knows what a set, a unit or a language is.
///
/// Everything is in the state, which can change, and nothing in the fixed
/// attributes: even the workout can be renamed while it runs.
@available(iOS 17.0, *)
struct WorkoutActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// The workout's name.
        var workout: String

        /// The exercise, or the line saying there is none yet.
        var exercise: String

        /// "Set 3 of 4", or empty.
        var position: String

        /// "Next: 80 kg × 8 reps", or empty when Gymfy would only be guessing.
        var next: String

        /// "3/4": the position again, for beside the camera.
        var chip: String

        /// When the rest ends, or nil when nothing is resting. A moment rather
        /// than a number of seconds: the system counts down to it by itself,
        /// with Gymfy suspended in the background.
        var restEndsAt: Date?

        /// The whole rest, for the bar that fills up towards the end of it.
        var restTotalSeconds: Double

        /// What "Log set" sends back to Dart, or empty for no button.
        var logCommand: String

        /// The app's accent colour and what is readable on it, as ARGB.
        var accent: UInt32
        var onAccent: UInt32

        // The fixed words, in the app's language.
        var logLabel: String
        var skipRestLabel: String
        var restingLabel: String
        var restOverLabel: String
        var tapToOpenLabel: String

        /// Set when a button was pressed and there was no Gymfy to answer:
        /// iOS had ended it. The buttons then go, and the Live Activity says
        /// to tap it instead.
        var detached = false
    }
}

@available(iOS 17.0, *)
extension WorkoutActivityAttributes.ContentState {
    /// Reads what Dart sent over the channel. Nil for anything but a map with
    /// at least a workout in it.
    init?(fields: [String: Any]) {
        guard let workout = fields["title"] as? String else { return nil }

        func text(_ key: String, or fallback: String = "") -> String {
            fields[key] as? String ?? fallback
        }
        // NSNumber: every Dart int arrives as one, whatever its size.
        func number(_ key: String) -> NSNumber? { fields[key] as? NSNumber }

        self.workout = workout
        let exercise = text("exercise")
        // No exercise in the workout yet: the line that says so.
        self.exercise = exercise.isEmpty ? text("text") : exercise
        position = text("position")
        next = text("next")
        chip = text("chip")
        let endsAtMs = number("restEndsAtMs")?.doubleValue ?? 0
        restEndsAt = endsAtMs > 0 ? Date(timeIntervalSince1970: endsAtMs / 1000) : nil
        restTotalSeconds = number("restTotalSeconds")?.doubleValue ?? 0
        logCommand = text("logCommand")
        accent = number("accent")?.uint32Value ?? 0xFFFF_FFFF
        onAccent = number("onAccent")?.uint32Value ?? 0xFF00_0000
        logLabel = text("logLabel", or: "Log set")
        skipRestLabel = text("skipRestLabel", or: "Skip rest")
        restingLabel = text("subText")
        restOverLabel = text("restOverLabel", or: "Rest over")
        tapToOpenLabel = text("tapToOpenLabel", or: "Tap to open Gymfy")
    }
}
