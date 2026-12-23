import ActivityKit
import Flutter
import UIKit

/// The iPhone side of the workout's live display: Dart shows and clears it
/// through here, and its buttons come back in through here.
///
/// The same channel and the same method names as on Android, where one
/// hand-written channel carries the notification and the watch (see
/// WearBridge.kt) — hence "wear" in a name used on a platform without a watch
/// app. One door means one handler in Dart, so a set logged from the Dynamic
/// Island cannot behave differently from one logged anywhere else.
@MainActor
final class LiveActivityChannel {
    static let shared = LiveActivityChannel()

    private static let name = "de.kopten.gymfy/wear"

    private init() {}

    /// Called once per launch, before anything else: a button can start this
    /// process with no screen and no Flutter engine at all.
    func start() {
        guard #available(iOS 17.0, *) else { return }
        WorkoutCommandHandler.deliver = { command in
            await WorkoutActivityController.shared.deliver(command)
        }
    }

    /// Called when a Flutter engine is up.
    func register(with messenger: FlutterBinaryMessenger) {
        let channel = FlutterMethodChannel(name: Self.name, binaryMessenger: messenger)
        channel.setMethodCallHandler { call, result in
            guard #available(iOS 17.0, *) else {
                // Before iOS 17 there are no buttons on a Live Activity, and
                // Gymfy shows none at all: the "rest over" alert is all there
                // is, as before.
                switch call.method {
                case "showWorkoutNotification": result(false)
                case "liveDisplayStatus": result("unsupported")
                case "clearWorkoutNotification", "openLiveDisplaySettings": result(nil)
                default: result(FlutterMethodNotImplemented)
                }
                return
            }

            let controller = WorkoutActivityController.shared
            switch call.method {
            case "showWorkoutNotification":
                guard
                    let fields = call.arguments as? [String: Any],
                    let state = WorkoutActivityAttributes.ContentState(fields: fields)
                else {
                    result(FlutterError(code: "bad_args", message: "expected a map", details: nil))
                    return
                }
                controller.enqueue { result(await controller.show(state)) }
            case "clearWorkoutNotification":
                controller.enqueue {
                    await controller.clear()
                    result(nil)
                }
            case "liveDisplayStatus":
                result(ActivityAuthorizationInfo().areActivitiesEnabled ? "on" : "off")
            case "openLiveDisplaySettings":
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
                result(nil)
            default:
                result(FlutterMethodNotImplemented)
            }
        }

        if #available(iOS 17.0, *) {
            WorkoutActivityController.shared.channel = channel
        }
    }
}

/// Starts, updates and ends the one Live Activity.
@available(iOS 17.0, *)
@MainActor
final class WorkoutActivityController {
    static let shared = WorkoutActivityController()

    /// The way to Dart, or nil while there is no engine.
    var channel: FlutterMethodChannel?

    /// Counts what Dart has sent, so [deliver] can tell when the answer to a
    /// button has been drawn. Zero means Dart has not spoken in this process.
    private var revision = 0

    /// A workout iOS would not let us show: Gymfy was not in the foreground, or
    /// Live Activities were switched off for it. Tried again when Gymfy comes
    /// to the front, by which time either may have changed.
    private var refused: WorkoutActivityAttributes.ContentState?

    /// The last thing in the queue. See [enqueue].
    private var last: Task<Void, Never> = Task {}

    private init() {
        NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor in WorkoutActivityController.shared.retry() }
        }
    }

    /// Runs [work] after everything queued before it. Updating and ending are
    /// asynchronous, and a "clear" that overtook a "show" would leave a
    /// finished workout on the lock screen.
    func enqueue(_ work: @escaping @MainActor () async -> Void) {
        let previous = last
        last = Task { @MainActor in
            await previous.value
            await work()
        }
    }

    /// The Live Activity on screen, if there is one — found by asking iOS
    /// rather than remembered, because it outlives this process.
    private var running: Activity<WorkoutActivityAttributes>? {
        Activity<WorkoutActivityAttributes>.activities.first {
            $0.activityState == .active || $0.activityState == .stale
        }
    }

    /// Starts or updates it, and says whether it is there.
    func show(_ state: WorkoutActivityAttributes.ContentState) async -> Bool {
        revision += 1
        refused = state
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return false }

        if let activity = running {
            refused = nil
            await activity.update(content(state))
            return true
        }
        do {
            _ = try Activity.request(
                attributes: WorkoutActivityAttributes(),
                content: content(state),
                // No push: Gymfy has no server, and everything that changes
                // here is changed by the app itself.
                pushType: nil
            )
            refused = nil
            return true
        } catch {
            // Most likely because Gymfy is in the background, where iOS lets
            // an app update a Live Activity but not start one.
            return false
        }
    }

    /// Ends it at once, and any that were left behind.
    func clear() async {
        revision += 1
        refused = nil
        for activity in Activity<WorkoutActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private func retry() {
        // Looked up in its turn, not now: a "clear" already in the queue would
        // otherwise be followed by the workout it has just ended.
        enqueue {
            guard let state = self.refused else { return }
            _ = await self.show(state)
        }
    }

    /// From the end of the rest on, what is shown is out of date: iOS redraws
    /// it then as stale, and it says "Rest over" instead of 0:00 — even with
    /// Gymfy suspended.
    private func content(
        _ state: WorkoutActivityAttributes.ContentState
    ) -> ActivityContent<WorkoutActivityAttributes.ContentState> {
        ActivityContent(state: state, staleDate: state.restEndsAt)
    }

    /// Hands a button's command to Dart and waits until it has been dealt
    /// with and the result is on screen.
    func deliver(_ command: String) async {
        // Nobody to hand it to: iOS had ended Gymfy, and the button started a
        // process with no workout in it. Doing nothing would look like a dead
        // button, so the buttons make way for "Tap to open Gymfy".
        guard let channel, revision > 0 else {
            await detach()
            return
        }

        let before = revision
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let answer = OneAnswer(continuation)
            channel.invokeMethod("watchCommand", arguments: command) { _ in answer.give() }
            // A guard, not the plan: Dart normally answers in milliseconds.
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { answer.give() }
        }

        // Dart has written the set and started the rest by now, and sends the
        // new state a moment later. Leaving before it arrives could have iOS
        // suspend Gymfy with the old one still on screen. Up to a second,
        // because a command that changed nothing sends nothing.
        var waits = 0
        while revision == before, waits < 20 {
            waits += 1
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        await last.value
    }

    private func detach() async {
        guard let activity = running else { return }
        var state = activity.content.state
        state.detached = true
        await activity.update(content(state))
    }
}

/// Resumes a continuation the first time it is asked to, and only then:
/// resuming one twice crashes.
private final class OneAnswer {
    private var continuation: CheckedContinuation<Void, Never>?

    init(_ continuation: CheckedContinuation<Void, Never>) {
        self.continuation = continuation
    }

    /// Main thread only, which is where both callers are.
    func give() {
        continuation?.resume()
        continuation = nil
    }
}
