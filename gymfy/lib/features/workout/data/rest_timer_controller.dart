import 'dart:async';
import 'dart:convert';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../shared/data/notification_service.dart';
import '../../../shared/data/settings_repository.dart';
import '../../settings/data/notification_preferences.dart';
import '../../workout_notification/data/workout_notification.dart';
import 'rest_timer_repository.dart';

part 'rest_timer_controller.g.dart';

/// A rest countdown in progress.
typedef RestTimerState = ({
  String exerciseId,
  String exerciseName,

  /// What the timer was started with, so the bar can show progress.
  int totalSeconds,

  /// Seconds left. Reaches zero and stays there until dismissed, so the bar can
  /// say "rest over" rather than vanishing the moment it finishes.
  int remainingSeconds,
});

/// Setting key for the rest in progress, so it outlives the app being killed.
///
/// Android kills a backgrounded app whenever it wants the memory — opening the
/// camera to film a set is enough on some phones — but the shade countdown and
/// the "rest over" alarm belong to the system and carry on regardless. Written
/// down here, the rest is still on screen when the app is opened again, rather
/// than gone while its alarm goes off a minute later for nothing visible.
///
/// The key-value settings table rather than a table of its own: it is one small
/// value, and this way it needs no schema change.
const runningRestSetting = 'rest_timer_in_progress';

/// The one rest timer.
///
/// Deliberately app-wide and single: you rest between sets of one exercise at a
/// time, and two countdowns at once would be a bug rather than a feature.
/// Starting a new one replaces whatever was running, notification included.
///
/// Null means no timer is running.
///
/// The countdown is driven from a wall-clock deadline rather than by counting
/// ticks, so a dropped or throttled tick — which is exactly what happens when
/// the screen sleeps mid-set — can't make the timer drift slow.
@Riverpod(keepAlive: true)
class RestTimer extends _$RestTimer {
  Timer? _ticker;
  DateTime? _deadline;

  /// Whether a rest was started or stopped since launch, which makes whatever
  /// [_restore] finds out of date.
  bool _superseded = false;

  @override
  RestTimerState? build() {
    ref.onDispose(_stopTicker);

    // Kept loaded for as long as the timer lives, which is the whole app: it is
    // watched from the root, through the watch sync and the workout
    // notification. Every one of these is read synchronously at the moment a
    // rest starts or ends, and a synchronous read of a stream nothing listens
    // to never sees its row — Riverpod pauses a provider whose last listener
    // has gone, and a bare `read` is a listen that ends at once. Without these,
    // after a cold start every rest was 1:30 and the alert and vibrate
    // switches were ignored, until the settings screen happened to be opened.
    ref.listen(defaultRestProvider, (_, _) {});
    ref.listen(restOverridesProvider, (_, _) {});
    ref.listen(restTimerAlertsProvider, (_, _) {});
    ref.listen(restTimerVibrateProvider, (_, _) {});

    _restore();
    return null;
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  /// Whether the user wants rest-timer notifications at all. Covers both the
  /// live countdown in the shade and the alert when it finishes — one setting,
  /// because they're one notification that changes as the rest ends.
  bool get _notificationsOn => ref.read(restTimerAlertsProvider).value ?? true;

  bool get _vibrate => ref.read(restTimerVibrateProvider).value ?? true;

  /// Whether the ongoing workout notification is on screen.
  ///
  /// While it is, it carries the countdown itself, and a second ongoing
  /// notification counting down the same rest would only be clutter in the
  /// shade. Only the countdown moves there: the "rest over" alert still comes
  /// from here, because it has to interrupt and the workout notification is
  /// silent.
  bool get _countdownShownElsewhere =>
      ref.read(workoutNotificationSyncProvider.notifier).posted;

  /// Puts the live countdown in the shade and arms the backstop alarm.
  ///
  /// Both, because they cover different failures: the countdown is drawn by
  /// Android and stays correct even if this app is frozen, but it can't make a
  /// sound when it reaches zero. The alarm can, if the app isn't running by
  /// then to do it itself.
  Future<void> _showRest({
    required String exerciseName,
    required int seconds,
  }) async {
    // Everything off `ref` is read up front, before any await. `adjust` calls
    // this without waiting for it, so the provider can be disposed part-way
    // through — reading `ref` after that gap throws.
    final notifications = ref.read(notificationServiceProvider);
    final wanted = _notificationsOn;
    final vibrate = _vibrate;
    final elsewhere = _countdownShownElsewhere;

    // Clear whatever was there first: without this, stopping one timer and
    // starting another could leave the old alarm to fire.
    await notifications.cancelRestOver();
    if (!wanted) return;
    if (!elsewhere) {
      await notifications.showRestRunning(
        seconds: seconds,
        exerciseName: exerciseName,
      );
    }
    await notifications.scheduleRestOver(
      seconds: seconds,
      exerciseName: exerciseName,
      vibrate: vibrate,
    );
  }

  /// Starts (or restarts) a rest countdown for one exercise.
  Future<void> start({
    required String exerciseId,
    required String exerciseName,
    required int seconds,
  }) async {
    final total = clampRestSeconds(seconds);
    final settings = ref.read(settingsRepositoryProvider);
    _superseded = true;
    _stopTicker();
    _deadline = DateTime.now().add(Duration(seconds: total));
    state = (
      exerciseId: exerciseId,
      exerciseName: exerciseName,
      totalSeconds: total,
      remainingSeconds: total,
    );
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());

    await _showRest(exerciseName: exerciseName, seconds: total);
    await _remember(settings);
  }

  /// Picks up a rest the app was killed in the middle of. See
  /// [runningRestSetting].
  ///
  /// Quietly: nothing is posted again, because what was posted — the shade
  /// countdown and the alarm — is still there. A rest that ran out while the
  /// app was gone is dropped instead; its alarm has already said so.
  Future<void> _restore() async {
    final settings = ref.read(settingsRepositoryProvider);
    final String? raw;
    try {
      raw = await settings.readRaw(runningRestSetting);
    } catch (_) {
      // No database to read, so nothing to restore. The timer works without.
      return;
    }
    // A rest started or stopped while that was being read is the one that
    // counts, and its own entry must not be cleared from under it.
    if (!ref.mounted || _superseded || raw == null) return;

    final saved = _parseSavedRest(raw);
    final remaining = saved == null ? null : _secondsUntil(saved.deadline);
    if (saved == null || remaining == null || remaining <= 0) {
      await _forget(settings);
      return;
    }

    _deadline = saved.deadline;
    state = (
      exerciseId: saved.exerciseId,
      exerciseName: saved.exerciseName,
      totalSeconds: saved.totalSeconds,
      remainingSeconds: remaining,
    );
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  /// Writes the rest in progress down, for [_restore].
  ///
  /// Takes the repository rather than reading it, so a caller can read `ref`
  /// before an await. Never throws: the countdown on screen is the real timer,
  /// and failing to write down its backup must not stop it.
  Future<void> _remember(SettingsRepository settings) async {
    final current = state;
    final deadline = _deadline;
    if (current == null || deadline == null) return _forget(settings);
    try {
      await settings.write(
        runningRestSetting,
        jsonEncode({
          'exerciseId': current.exerciseId,
          'exerciseName': current.exerciseName,
          'totalSeconds': current.totalSeconds,
          'deadlineMs': deadline.millisecondsSinceEpoch,
        }),
      );
    } catch (_) {
      // See above: the timer carries on without its backup.
    }
  }

  /// Removes what [_remember] wrote, once there is no rest left to restore.
  Future<void> _forget(SettingsRepository settings) async {
    try {
      await settings.clear(runningRestSetting);
    } catch (_) {
      // Left behind, it is dropped at the next launch as a rest long over.
    }
  }

  /// Whole seconds left until [deadline], rounded up.
  ///
  /// Up, not down: the ticker fires a hair after each second, and truncating
  /// turned 1:30 into 1:28 on the first tick and announced the rest as over
  /// about a second before the alarm it cancels was due.
  static int _secondsUntil(DateTime deadline) =>
      (deadline.difference(DateTime.now()).inMicroseconds /
              Duration.microsecondsPerSecond)
          .ceil();

  void _tick() {
    final current = state;
    final deadline = _deadline;
    if (current == null || deadline == null) {
      _stopTicker();
      return;
    }

    final remaining = _secondsUntil(deadline);
    if (remaining <= 0) {
      _stopTicker();
      state = (
        exerciseId: current.exerciseId,
        exerciseName: current.exerciseName,
        totalSeconds: current.totalSeconds,
        remainingSeconds: 0,
      );
      // Nothing left to pick up if the app is killed from here on.
      _forget(ref.read(settingsRepositoryProvider));
      // We're still running, so announce it ourselves rather than leaving it to
      // the alarm — immediate and reliable, where an inexact alarm can lag.
      // This also cancels the alarm, so it can't buzz again a moment later.
      if (_notificationsOn) {
        ref
            .read(notificationServiceProvider)
            .notifyRestOver(
              exerciseName: current.exerciseName,
              vibrate: _vibrate,
            );
      }
      return;
    }
    state = (
      exerciseId: current.exerciseId,
      exerciseName: current.exerciseName,
      totalSeconds: current.totalSeconds,
      remainingSeconds: remaining,
    );
  }

  /// Adds (or with a negative [delta], removes) time from a running timer.
  ///
  /// Extends the total as well as the remaining time, so the progress bar stays
  /// honest instead of jumping backwards.
  void adjust(int delta) {
    final current = state;
    final deadline = _deadline;
    if (current == null || deadline == null) return;

    // Moved by whole seconds from where it was, not re-based on now: re-basing
    // dropped the part of a second already counted, so each +30s crept the
    // deadline earlier.
    final moved = deadline.add(Duration(seconds: delta));
    final remaining = _secondsUntil(moved);
    if (remaining <= 0) {
      // Adjusting down past zero means "I'm done resting".
      stop();
      return;
    }
    _deadline = moved;
    state = (
      exerciseId: current.exerciseId,
      exerciseName: current.exerciseName,
      totalSeconds: current.totalSeconds + delta,
      remainingSeconds: remaining,
    );

    // Both the shade countdown and the alarm were set against the old deadline.
    _showRest(exerciseName: current.exerciseName, seconds: remaining);
    _remember(ref.read(settingsRepositoryProvider));
  }

  /// Clears the timer and any pending notification.
  void stop() {
    _superseded = true;
    _stopTicker();
    _deadline = null;
    state = null;
    ref.read(notificationServiceProvider).cancelRestOver();
    _forget(ref.read(settingsRepositoryProvider));
  }
}

/// A rest as [RestTimer._remember] wrote it down.
typedef _SavedRest = ({
  String exerciseId,
  String exerciseName,
  int totalSeconds,
  DateTime deadline,
});

/// Reads back what [RestTimer._remember] wrote, or null for anything else.
///
/// Anything else is possible — a value from a build that stored it
/// differently, say — and is dropped rather than trusted.
_SavedRest? _parseSavedRest(String raw) {
  final Object? json;
  try {
    json = jsonDecode(raw);
  } on FormatException {
    return null;
  }
  if (json case {
    'exerciseId': final String exerciseId,
    'exerciseName': final String exerciseName,
    'totalSeconds': final int totalSeconds,
    'deadlineMs': final int deadlineMs,
  } when totalSeconds > 0) {
    return (
      exerciseId: exerciseId,
      exerciseName: exerciseName,
      totalSeconds: totalSeconds,
      deadline: DateTime.fromMillisecondsSinceEpoch(deadlineMs),
    );
  }
  return null;
}
