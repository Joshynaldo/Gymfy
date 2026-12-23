import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// The running workout on the lock screen and in the Dynamic Island.
///
/// The system's own colours throughout, so it reads on any wallpaper and in
/// light and dark; the one colour of its own is Gymfy's accent, which comes
/// from the app with every update.
struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenView(workout: WorkoutDisplay(context))
        } dynamicIsland: { context in
            let workout = WorkoutDisplay(context)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    ExerciseLines(workout: workout)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    StatusView(workout: workout)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        NextLine(workout: workout)
                        ActionButtons(workout: workout)
                    }
                    .padding(.horizontal, 4)
                    .padding(.top, 4)
                }
            } compactLeading: {
                WorkoutIcon()
                    .foregroundStyle(workout.accent)
            } compactTrailing: {
                CompactStatus(workout: workout)
            } minimal: {
                // The size of a coin, shared with another app's activity: the
                // countdown while there is one, and otherwise just the sign
                // that a workout is running.
                if let rest = workout.rest {
                    Countdown(rest: rest)
                        .font(.caption2)
                        .foregroundStyle(workout.accent)
                } else {
                    WorkoutIcon()
                        .foregroundStyle(workout.accent)
                }
            }
            .keylineTint(workout.accent)
        }
    }
}

/// What to draw right now: the state from Dart, and what the clock has made of
/// it since.
struct WorkoutDisplay {
    let state: WorkoutActivityAttributes.ContentState

    /// The rest as a stretch of time, or nil when nothing is resting.
    let rest: ClosedRange<Date>?

    /// The rest ran out while Gymfy was suspended and could not say so. The
    /// app marks the activity stale from the end of the rest, which has iOS
    /// draw it once more at that moment, with no app involved.
    let restJustEnded: Bool

    init(_ context: ActivityViewContext<WorkoutActivityAttributes>) {
        state = context.state
        guard let end = state.restEndsAt else {
            rest = nil
            restJustEnded = false
            return
        }
        if context.isStale || end <= .now {
            rest = nil
            restJustEnded = true
            return
        }
        // Never negative: a range that ends before it starts crashes.
        rest = end.addingTimeInterval(-max(state.restTotalSeconds, 1))...end
        restJustEnded = false
    }

    var accent: Color { Color(argb: state.accent) }
    var onAccent: Color { Color(argb: state.onAccent) }
}

// MARK: - Lock screen

/// Also what an iPhone without a Dynamic Island shows, and StandBy.
private struct LockScreenView: View {
    let workout: WorkoutDisplay

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(workout.state.workout)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    ExerciseLines(workout: workout)
                    NextLine(workout: workout)
                }
                Spacer(minLength: 8)
                StatusView(workout: workout)
            }
            if let rest = workout.rest {
                // Fills up towards the end of the rest, like the ring in the
                // app and on the watch.
                ProgressView(
                    timerInterval: rest,
                    countsDown: false,
                    label: { EmptyView() },
                    currentValueLabel: { EmptyView() }
                )
                .tint(workout.accent)
            }
            ActionButtons(workout: workout)
        }
        .padding(16)
    }
}

// MARK: - Pieces

private struct WorkoutIcon: View {
    var body: some View {
        Image(systemName: "dumbbell.fill")
            .accessibilityHidden(true)
    }
}

/// The exercise, and which set of it.
private struct ExerciseLines: View {
    let workout: WorkoutDisplay

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(workout.state.exercise)
                .font(.headline)
                .lineLimit(1)
            if !workout.state.position.isEmpty {
                Text(workout.state.position)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

/// "Next: 80 kg × 8 reps" — what one tap on "Log set" will log.
private struct NextLine: View {
    let workout: WorkoutDisplay

    var body: some View {
        if !workout.state.next.isEmpty {
            Text(workout.state.next)
                .font(.subheadline)
                .lineLimit(1)
        }
    }
}

/// The countdown with its label, or "Rest over", or nothing.
private struct StatusView: View {
    let workout: WorkoutDisplay

    var body: some View {
        if let rest = workout.rest {
            VStack(alignment: .trailing, spacing: 0) {
                Text(workout.state.restingLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Countdown(rest: rest)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(workout.accent)
                    // A timer text claims all the width it is offered, which
                    // would squeeze the exercise's name out.
                    .frame(maxWidth: 84, alignment: .trailing)
            }
        } else if workout.restJustEnded {
            Text(workout.state.restOverLabel)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(workout.accent)
        }
    }
}

/// Beside the camera: the countdown, or "3/4".
private struct CompactStatus: View {
    let workout: WorkoutDisplay

    var body: some View {
        if let rest = workout.rest {
            Countdown(rest: rest)
                .foregroundStyle(workout.accent)
                .frame(maxWidth: 44)
        } else {
            Text(workout.state.chip)
                .monospacedDigit()
        }
    }
}

/// Counts down by itself, drawn by the system.
private struct Countdown: View {
    let rest: ClosedRange<Date>

    var body: some View {
        Text(timerInterval: rest, countsDown: true)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

/// The same buttons as the Android notification, by the same rules: "Log set"
/// only when Gymfy has real numbers to log, the two rest buttons only while
/// there is a rest to extend or skip.
private struct ActionButtons: View {
    let workout: WorkoutDisplay

    var body: some View {
        if workout.state.detached {
            // Tapping a Live Activity anywhere opens its app.
            Text(workout.state.tapToOpenLabel)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        } else {
            HStack(spacing: 8) {
                if !workout.state.logCommand.isEmpty {
                    Button(intent: WorkoutCommandIntent(command: workout.state.logCommand)) {
                        ButtonLabel(text: workout.state.logLabel)
                            .foregroundStyle(workout.onAccent)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(workout.accent)
                }
                if workout.rest != nil {
                    Button(intent: WorkoutCommandIntent(command: WorkoutCommand.addThirty)) {
                        // Reads the same in every language the app speaks.
                        ButtonLabel(text: "+30 s")
                    }
                    .buttonStyle(.bordered)
                    Button(intent: WorkoutCommandIntent(command: WorkoutCommand.skipRest)) {
                        ButtonLabel(text: workout.state.skipRestLabel)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }
}

private struct ButtonLabel: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            // "Pause überspringen" beside two others is a tight fit.
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity)
    }
}

private extension Color {
    /// The way Flutter writes a colour: 0xAARRGGBB, in sRGB.
    init(argb: UInt32) {
        self.init(
            .sRGB,
            red: Double((argb >> 16) & 0xFF) / 255,
            green: Double((argb >> 8) & 0xFF) / 255,
            blue: Double(argb & 0xFF) / 255,
            opacity: Double((argb >> 24) & 0xFF) / 255
        )
    }
}
