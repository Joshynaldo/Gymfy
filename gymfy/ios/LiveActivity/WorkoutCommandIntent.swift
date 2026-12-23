import AppIntents

// Compiled into BOTH targets, like WorkoutActivityAttributes.swift: the
// widget extension needs the type to put it on a button, and Runner needs it
// because that is where iOS runs it.

/// The commands the rest buttons send. Must match `WearBridge` in Dart, whose
/// watch and Android notification send the same two.
enum WorkoutCommand {
    static let addThirty = "rest.add30"
    static let skipRest = "rest.skip"
}

/// Who answers a button. Set by the app when it starts; never set in the
/// widget extension, where `perform()` does not run.
@available(iOS 17.0, *)
@MainActor
enum WorkoutCommandHandler {
    static var deliver: (@MainActor (String) async -> Void)?
}

/// One button on the Live Activity.
///
/// A LiveActivityIntent rather than a plain AppIntent, because that is what
/// makes iOS run it in the app's process — waking Gymfy in the background,
/// without opening it — where the running workout is. The command goes to
/// Dart unread, into the same handler the watch's commands use.
@available(iOS 17.0, *)
struct WorkoutCommandIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Workout control"

    /// Not something to find in Shortcuts or ask Siri for: it only means
    /// anything on the button it was made for.
    static let isDiscoverable = false

    /// Usable with the iPhone locked on the bench, as far as iOS allows it.
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "Command")
    var command: String

    init() {
        command = ""
    }

    init(command: String) {
        self.command = command
    }

    /// Returns once the set is written and the Live Activity is redrawn: iOS
    /// may suspend Gymfy again as soon as this is done.
    @MainActor
    func perform() async throws -> some IntentResult {
        await WorkoutCommandHandler.deliver?(command)
        return .result()
    }
}
