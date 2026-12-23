package de.kopten.gymfy

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Takes the countdown off the workout notification when the rest is over, if
 * Gymfy is not running to do it itself.
 *
 * The system draws the countdown, so it keeps moving while this process is
 * frozen — and keeps moving past zero, "-0:01, -0:02", because a chronometer
 * has no end. Normally Dart re-posts the notification at zero. Frozen or
 * gone, which is the usual state of an app behind a locked screen, it cannot,
 * so an alarm does.
 *
 * Not an exact one: that needs a permission the user would have to grant by
 * hand, and Play reserves it for alarm clocks. An ordinary alarm may come
 * late by up to three quarters of the time it was set for, which on a two
 * minute rest is a minute and a half of nonsense in the shade. So it is
 * walked up to the deadline instead: each step is set so that even its
 * latest delivery is not past the end of the rest, and an early one sets the
 * next.
 *
 * Makers may batch alarms harder than Android does. A OnePlus on Android 17
 * with its screen off put this one, and the "rest over" alert's, on its next
 * full five minutes. Only punctuality is lost, and only if Gymfy is frozen by
 * then: otherwise Dart is first and cancels this.
 */
object WorkoutRestAlarm {
    /** Below this, Android delivers an ordinary alarm without slack. */
    private const val LAST_STEP_MS = 10_000L

    fun schedule(context: Context, restEndsAtMs: Long) {
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        val now = System.currentTimeMillis()
        // Not setAndAllowWhileIdle: in Doze those are rationed per app, and
        // the "rest over" alert, which has to be heard, uses the same ration.
        alarms.set(AlarmManager.RTC_WAKEUP, now + step(restEndsAtMs - now), intent(context))
    }

    /** Drops the alarm: the rest was skipped, extended, or is already over. */
    fun cancel(context: Context) {
        context.getSystemService(AlarmManager::class.java)?.cancel(intent(context))
    }

    /**
     * How long to wait before looking again, with [remaining] milliseconds
     * of rest left. 4/7 because 4/7 and three quarters of that on top is 1.
     */
    private fun step(remaining: Long): Long =
        if (remaining <= LAST_STEP_MS) remaining.coerceAtLeast(0) else remaining * 4 / 7

    private fun intent(context: Context): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, WorkoutRestReceiver::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
}

/** Where [WorkoutRestAlarm] arrives. */
class WorkoutRestReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        WorkoutNotification.restOver(context)
    }
}
