// How long a workout took — and the one case where the honest answer is that
// nobody knows.
//
// A session stores when it started and when it finished, and for anything
// logged in this app the difference between them is the length. Importing
// broke that assumption: StrengthLog's export records when the workout *file*
// was last closed rather than when training stopped, so a session left open
// until the next one was started exports an end days later. Those ends are
// thrown away on the way in (see `plausibleEnd`), which leaves a finished
// session whose start and end are the same instant.
//
// That is not a workout of zero length. It is a workout whose length the file
// never recorded, and the two have to read differently: "0 min" on a session
// with eighteen logged sets is a confident statement of something false.
//
// The rule lives here, in one place, because four screens ask the question —
// the workout summary, the Home card, the year grid and the training totals —
// and three different answers across them would be worse than any one of them
// being wrong.

/// How long a session took, or null when that is not known.
///
/// Null has three causes, and every caller treats them the same way — by
/// saying nothing rather than printing a number:
///
///  - [completedAt] is null: the session is still running.
///  - It is before [startedAt]: the clock moved, and the difference is not a
///    duration.
///  - It equals [startedAt]: the length was never recorded. This is what an
///    import writes when the file's end time was not usable, and what a
///    session started and finished inside one second looks like, since the
///    database stores whole seconds.
///
/// A session with no known length still *happened*. Nothing here decides
/// whether it counts as training — that is `completedAt != null`, and it stays
/// true either way.
Duration? sessionLength(DateTime startedAt, DateTime? completedAt) {
  if (completedAt == null) return null;
  if (!completedAt.isAfter(startedAt)) return null;
  return completedAt.difference(startedAt);
}

/// The longest a workout is allowed to have lasted for its end time to be
/// believed.
///
/// Four hours, chosen off the two real exports rather than picked as a round
/// number. A year of Hevy workouts runs 25 to 165 minutes, and the longest is
/// 2h 45m. The StrengthLog file's believable durations stop at 176 minutes and
/// the record-close artefacts start at 269 — a clean gap, with the ceiling in
/// the middle of it.
///
/// It was six hours first, which let five artefacts through: one of them still
/// put its workout on the following day, which is the whole defect this is
/// here to prevent.
///
/// It lives here rather than with the importer because the app's own Finish
/// needs it too: a workout left open overnight and finished the next morning
/// is the same artefact, made on the phone instead of in someone else's file.
const maxWorkoutDuration = Duration(hours: 4);

/// An end time, or null when it is not one.
///
/// StrengthLog's `end` column is when the workout *record* was last closed,
/// not when training stopped — so a session left open until the next one was
/// started exports an end days later. In the real export, ten of thirty
/// workouts ended on a different calendar day from the one they were trained
/// on, and one claimed 33 days of continuous training. Tapping Finish on a
/// workout forgotten since yesterday stamps exactly the same kind of end.
///
/// That is not a cosmetic problem. The year activity dates each square by the
/// *end* and shades it by the duration, so those ten workouts appeared on the
/// wrong day, and the long one would have saturated a month of the map. Nulled
/// rather than clipped to six hours: nothing has told us anything usable about
/// when this workout finished, and inventing a plausible-looking end would put
/// a number on screen that no one could tell was made up.
///
/// A genuine session that runs past midnight is kept — the real Hevy export
/// has one starting 23:50 and ending 02:14, and it is a workout, not an error.
DateTime? plausibleEnd(DateTime start, DateTime? end) {
  if (end == null) return null;
  if (end.isBefore(start)) return null;
  if (end.difference(start) > maxWorkoutDuration) return null;
  return end;
}
