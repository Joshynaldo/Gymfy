package de.kopten.gymfy

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Bundle
import android.provider.Settings

/**
 * The running workout as one ongoing notification: the exercise, the set,
 * the rest countdown, and buttons to log the set and steer the rest.
 *
 * Built by hand rather than through flutter_local_notifications, which posts
 * the rest timer's own notifications. That plugin routes a button press into
 * a *background* Flutter engine of its own, with none of the running
 * workout's state; these buttons have to reach the engine that is already
 * running, so they are broadcasts to [WorkoutActionReceiver], which hands
 * them to [WearBridge.deliver] — the same door, and on the Dart side the same
 * handler, as a command from the watch.
 *
 * Same rule as the watch, too: Dart decides every word, in the app's language
 * — the button labels and the channel's name included. This side draws what
 * it is given and knows nothing about sets or units; the English it holds is
 * only a fallback for a field that did not arrive, and "+30 s", which reads
 * the same in every language the app speaks.
 *
 * From Android 16 on it also asks to be a Live Update: the same notification,
 * shown by the system as a chip in the status bar and on top of the lock
 * screen. Manufacturers feed their own displays from the same request (Live
 * Alerts on OnePlus and Oppo, the Now Bar on Samsung), so there is no code
 * for any of them here. Below Android 16 it looks the way it always has.
 */
object WorkoutNotification {
    /** Method names on the channel. Must match `WorkoutNotificationBridge` in Dart. */
    const val SHOW_METHOD = "showWorkoutNotification"
    const val CLEAR_METHOD = "clearWorkoutNotification"
    const val LIVE_STATUS_METHOD = "liveDisplayStatus"
    const val OPEN_LIVE_SETTINGS_METHOD = "openLiveDisplaySettings"

    private const val CHANNEL_ID = "workout_in_progress"

    /**
     * Not 1: flutter_local_notifications posts the rest timer's countdown and
     * its "rest over" alert under id 1, and the alert has to be able to
     * appear without replacing this.
     */
    private const val NOTIFICATION_ID = 2

    /** Commands the rest buttons send. Must match `WearBridge` in Dart. */
    const val COMMAND_ADD_THIRTY = "rest.add30"
    const val COMMAND_SKIP_REST = "rest.skip"

    /**
     * Where the "tap to open" line rides along on the notification itself, so
     * [detach] can still say it in the app's language once nothing in Dart is
     * running to ask.
     */
    private const val EXTRA_TAP_TO_OPEN = "de.kopten.gymfy.TAP_TO_OPEN"

    // The same idea for [restOver], which runs when the process that posted
    // the notification may be long gone: when the rest ends, whether the
    // first button is "Log set", what the chip says without a countdown, and
    // whether [detach] has already been here.
    private const val EXTRA_REST_ENDS_AT = "de.kopten.gymfy.REST_ENDS_AT"
    private const val EXTRA_HAS_LOG = "de.kopten.gymfy.HAS_LOG"
    private const val EXTRA_CHIP = "de.kopten.gymfy.CHIP"
    private const val EXTRA_PUBLIC_TITLE = "de.kopten.gymfy.PUBLIC_TITLE"
    private const val EXTRA_DETACHED = "de.kopten.gymfy.DETACHED"

    /**
     * Notification.EXTRA_REQUEST_PROMOTED_ONGOING, by value: the constant
     * only exists from Android 16's second release (36.1) on, and this
     * project compiles against 36.0. The extra is what the system reads.
     */
    private const val EXTRA_REQUEST_LIVE_UPDATE = "android.requestPromotedOngoing"

    private const val FALLBACK_NAME = "Workout in progress"

    // One request code per button, so their PendingIntents are three distinct
    // ones rather than one that each re-post overwrites.
    private const val REQUEST_LOG = 1
    private const val REQUEST_ADD_THIRTY = 2
    private const val REQUEST_SKIP = 3
    private const val REQUEST_OPEN = 4

    /**
     * Posts or updates the notification from the fields Dart sent: `title`,
     * `text`, `bigText`, `subText`, `restEndsAtMs`, `chip`, `accent` and
     * `logCommand`, plus the fixed words — `logLabel`, `skipRestLabel`,
     * `tapToOpenLabel`, `channelName` and `channelDescription`. The rest of
     * what Dart sends is for the iPhone's Live Activity.
     *
     * Does nothing without notification permission, or with this one channel
     * switched off in the system settings. The app works the same without it,
     * and asking is Dart's job, at a moment that makes sense.
     *
     * Returns whether it is actually on screen, because Dart moves the rest
     * countdown in here when it is — and has to keep the rest timer's own
     * countdown when it is not, or there would be none at all.
     */
    fun show(context: Context, fields: Map<String, Any?>): Boolean {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return false
        if (!manager.areNotificationsEnabled()) return false
        ensureChannel(
            manager,
            name = channelName(fields),
            description = fields["channelDescription"] as? String
                ?: "The current set and rest, with buttons to log and skip",
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            manager.getNotificationChannel(CHANNEL_ID)?.importance ==
            NotificationManager.IMPORTANCE_NONE
        ) {
            return false
        }

        val title = fields["title"] as? String ?: ""
        val text = fields["text"] as? String ?: ""
        val bigText = fields["bigText"] as? String ?: ""
        val subText = fields["subText"] as? String ?: ""
        // Number, not Long: the codec sends a small value as an Int.
        val restEndsAtMs = (fields["restEndsAtMs"] as? Number)?.toLong() ?: 0L
        val chip = fields["chip"] as? String ?: ""
        val accent = (fields["accent"] as? Number)?.toInt()
        val logCommand = fields["logCommand"] as? String ?: ""
        val logLabel = fields["logLabel"] as? String ?: "Log set"
        val skipRestLabel = fields["skipRestLabel"] as? String ?: "Skip rest"
        val tapToOpenLabel = fields["tapToOpenLabel"] as? String ?: "Tap to open Gymfy"
        val resting = restEndsAtMs > 0

        val builder = newBuilder(context)
            .setSmallIcon(R.drawable.ic_launcher_monochrome)
            .setContentTitle(title)
            .setContentText(text)
            // Tapping the body always opens the app, engine or no engine.
            .setContentIntent(openApp(context))
            // A workout in progress is not a message to swipe away. It goes
            // when the workout does.
            .setOngoing(true)
            // Updated after every set and every rest: none of that may buzz.
            .setOnlyAlertOnce(true)
            // Private, not public: on the lock screen in full — buttons and
            // all, where they are worth most, the phone on the bench between
            // sets — unless the user has asked Android to hide sensitive
            // content there. Then anyone picking the phone up sees only the
            // public version below, not the workout, the exercise and the
            // weight. PUBLIC would override that choice.
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(publicVersion(context, channelName(fields), restEndsAtMs))
            .setShowWhen(false)
            .addExtras(
                Bundle().apply {
                    putString(EXTRA_TAP_TO_OPEN, tapToOpenLabel)
                    putLong(EXTRA_REST_ENDS_AT, restEndsAtMs)
                    putBoolean(EXTRA_HAS_LOG, logCommand.isNotEmpty())
                    putString(EXTRA_CHIP, chip)
                    putString(EXTRA_PUBLIC_TITLE, channelName(fields))
                },
            )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            builder.setCategory(Notification.CATEGORY_WORKOUT)
        }
        if (bigText.isNotEmpty()) builder.setStyle(Notification.BigTextStyle().bigText(bigText))
        if (subText.isNotEmpty()) builder.setSubText(subText)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.BAKLAVA) {
            // Only a request. The system grants it to an ongoing notification
            // in one of its own styles, with a title and without a coloured
            // background — all true of this one — unless the user has turned
            // live updates off for Gymfy.
            builder.addExtras(Bundle().apply { putBoolean(EXTRA_REQUEST_LIVE_UPDATE, true) })
            // Not while resting: this text would win over the countdown, and
            // the countdown is what the chip is for.
            if (!resting && chip.isNotEmpty()) builder.setShortCriticalText(chip)
            if (accent != null) builder.setColor(accent)
        }

        if (resting) {
            // The three lines that make the system do the counting, as in the
            // watch's RestNotification: `when` is the deadline, the
            // chronometer renders the difference, and countDown runs it
            // towards zero. It keeps moving while this process is frozen,
            // which is the normal state of an app in a pocket.
            builder
                .setWhen(restEndsAtMs)
                .setShowWhen(true)
                .setUsesChronometer(true)
                .setChronometerCountDown(true)
        }

        if (logCommand.isNotEmpty()) {
            builder.addAction(action(context, logLabel, command(context, REQUEST_LOG, logCommand)))
        }
        // Only while there is a rest to extend or skip: a dead button is
        // worse than an absent one — the same call the watch makes.
        if (resting) {
            builder.addAction(
                action(context, "+30 s", command(context, REQUEST_ADD_THIRTY, COMMAND_ADD_THIRTY)),
            )
            builder.addAction(
                action(context, skipRestLabel, command(context, REQUEST_SKIP, COMMAND_SKIP_REST)),
            )
        }

        manager.notify(NOTIFICATION_ID, builder.build())
        if (resting) {
            WorkoutRestAlarm.schedule(context, restEndsAtMs)
        } else {
            WorkoutRestAlarm.cancel(context)
        }
        return true
    }

    /**
     * Takes the countdown and its two buttons off once the rest has run out,
     * leaving the next set. Called by [WorkoutRestAlarm].
     *
     * Rebuilt from the notification that is showing, like [detach] and for
     * the same reason: this process may have been started by the alarm.
     *
     * Does nothing when Dart got there first, or has moved the deadline since
     * (its re-post set an alarm of its own, but this one may already have
     * been on its way).
     */
    fun restOver(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        val showing = showing(manager) ?: return
        val extras = showing.extras
        val restEndsAtMs = extras.getLong(EXTRA_REST_ENDS_AT)
        if (restEndsAtMs <= 0) return
        if (System.currentTimeMillis() < restEndsAtMs) {
            WorkoutRestAlarm.schedule(context, restEndsAtMs)
            return
        }

        // On the notification itself, not through the builder: for one it has
        // recovered, what is already there wins over what is added.
        extras.putLong(EXTRA_REST_ENDS_AT, 0)

        val kept = (showing.actions ?: emptyArray()).take(if (extras.getBoolean(EXTRA_HAS_LOG)) 1 else 0)
        val builder = Notification.Builder.recoverBuilder(context, showing)
            .setUsesChronometer(false)
            .setChronometerCountDown(false)
            .setShowWhen(false)
            .setPublicVersion(
                publicVersion(
                    context,
                    extras.getString(EXTRA_PUBLIC_TITLE) ?: FALLBACK_NAME,
                    restEndsAtMs = 0,
                ),
            )
            .setActions(*kept.toTypedArray())
        // "Resting" goes with the rest. "Tap to open Gymfy" stays: it is
        // still the only thing the buttons do.
        if (!extras.getBoolean(EXTRA_DETACHED)) builder.setSubText(null)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.BAKLAVA) {
            extras.getString(EXTRA_CHIP)
                ?.takeIf { it.isNotEmpty() }
                ?.let { builder.setShortCriticalText(it) }
        }
        manager.notify(NOTIFICATION_ID, builder.build())
    }

    /**
     * Whether the notification may be shown as a Live Update, in the words of
     * Dart's `LiveDisplayStatus`.
     */
    fun liveDisplayStatus(context: Context): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.BAKLAVA) return "unsupported"
        val manager = context.getSystemService(NotificationManager::class.java)
            ?: return "unsupported"
        return when {
            manager.canPostPromotedNotifications() -> "on"
            // Android's own page for it, where the user can switch it on.
            // Seeing it needs the <queries> entry in the manifest.
            context.packageManager.resolveActivity(
                Intent(Settings.ACTION_APP_NOTIFICATION_PROMOTION_SETTINGS),
                0,
            ) != null -> "off"
            // The first release of Android 16 has neither the display nor
            // the page. A manufacturer building on it may have both under a
            // switch of its own, which no app can ask about.
            else -> "unknown"
        }
    }

    /**
     * Opens the system page with the switch for live updates — or, on a phone
     * whose manufacturer left that page out, Gymfy's notification settings.
     */
    fun openLiveDisplaySettings(context: Context) {
        val pages = buildList {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.BAKLAVA) {
                add(Settings.ACTION_APP_NOTIFICATION_PROMOTION_SETTINGS)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                add(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
            }
        }
        for (page in pages) {
            try {
                context.startActivity(
                    Intent(page)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
                return
            } catch (e: ActivityNotFoundException) {
                // The next one, then.
            }
        }
    }

    /**
     * What a locked phone shows when the user hides sensitive content: that a
     * workout is running, and the rest countdown — nothing that says what is
     * being trained or with what, and no buttons, so a passer-by cannot log a
     * set or end a rest either.
     */
    private fun publicVersion(
        context: Context,
        title: String,
        restEndsAtMs: Long,
    ): Notification {
        val builder = newBuilder(context)
            .setSmallIcon(R.drawable.ic_launcher_monochrome)
            // The channel's name, which is already the generic line in the
            // app's language: "Workout in progress".
            .setContentTitle(title)
            .setShowWhen(false)
        if (restEndsAtMs > 0) {
            builder
                .setWhen(restEndsAtMs)
                .setShowWhen(true)
                .setUsesChronometer(true)
                .setChronometerCountDown(true)
        }
        return builder.build()
    }

    private fun channelName(fields: Map<String, Any?>): String =
        fields["channelName"] as? String ?: FALLBACK_NAME

    /** This app's notification as it is on screen right now, if it is. */
    private fun showing(manager: NotificationManager): Notification? =
        manager.activeNotifications.firstOrNull { it.id == NOTIFICATION_ID }?.notification

    /** Removes the notification — the workout finished or was discarded. */
    fun clear(context: Context) {
        WorkoutRestAlarm.cancel(context)
        context.getSystemService(NotificationManager::class.java)?.cancel(NOTIFICATION_ID)
    }

    /**
     * Re-posts the notification with every button opening the app.
     *
     * For when there is no engine left to hand a command to: the activity was
     * destroyed, or Android killed the process and a button press started a
     * fresh one. Rebuilt from the notification that is actually showing
     * rather than from anything kept in memory, because in the second case
     * there is no memory — this process has never seen it.
     *
     * The buttons stay where they were, so the thumb that reaches for "Log
     * set" still finds it; it now opens Gymfy, which posts a live one again
     * as soon as it is running.
     */
    fun detach(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        val showing = showing(manager) ?: return
        // For a rest that ends after this: see [restOver].
        showing.extras.putBoolean(EXTRA_DETACHED, true)

        val open = openApp(context)
        val actions = (showing.actions ?: emptyArray())
            .map { Notification.Action.Builder(it.getIcon(), it.title, open).build() }
            .toTypedArray()
        val builder = Notification.Builder.recoverBuilder(context, showing)
            .setActions(*actions)
            // The one line Dart cannot write at the time, since nothing in
            // Dart is running: worded when the notification was last posted.
            .setSubText(showing.extras.getString(EXTRA_TAP_TO_OPEN) ?: "Tap to open Gymfy")
        manager.notify(NOTIFICATION_ID, builder.build())
    }

    /**
     * Creates the channel, or renames it. Android keeps everything else the
     * user changed about an existing channel and only takes the new name and
     * description — which is what lets it follow the app's language.
     */
    private fun ensureChannel(manager: NotificationManager, name: String, description: String) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            name,
            // Low: it sits in the shade and on the lock screen without ever
            // making a sound. The rest timer's "rest over" alert is the one
            // that interrupts, on its own channel.
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            this.description = description
            setShowBadge(false)
        }
        manager.createNotificationChannel(channel)
    }

    private fun newBuilder(context: Context): Notification.Builder =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }

    private fun action(context: Context, label: String, intent: PendingIntent) =
        Notification.Action.Builder(
            Icon.createWithResource(context, R.drawable.ic_launcher_monochrome),
            label,
            intent,
        ).build()

    /** A broadcast carrying [command] to [WorkoutActionReceiver]. */
    private fun command(context: Context, request: Int, command: String): PendingIntent {
        val intent = Intent(context, WorkoutActionReceiver::class.java)
            .setAction(WorkoutActionReceiver.ACTION)
            .putExtra(WorkoutActionReceiver.EXTRA_COMMAND, command)
        // UPDATE_CURRENT so a re-post replaces the extras: the log command
        // carries a new id every time the notification changes.
        return PendingIntent.getBroadcast(
            context,
            request,
            intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    /** Brings Gymfy to the front, the way the launcher icon does. */
    fun openApp(context: Context): PendingIntent =
        PendingIntent.getActivity(
            context,
            REQUEST_OPEN,
            launchIntent(context),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

    /**
     * MAIN/LAUNCHER, so an existing task comes to the front instead of a
     * second activity being stacked on top of it.
     */
    fun launchIntent(context: Context): Intent =
        Intent(context, MainActivity::class.java)
            .setAction(Intent.ACTION_MAIN)
            .addCategory(Intent.CATEGORY_LAUNCHER)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
}
