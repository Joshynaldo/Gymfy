/// Finds planned exercises that say the same thing twice, for the v30 cleanup.
///
/// Days planned before duplicates were refused can list a lift twice. A
/// workout only ever takes the first (see `SessionRepository.startSession`),
/// so an exact repeat is a line in the plan that does nothing.
///
/// [slots] are raw `workout_exercises` rows, column name to value. Returns the
/// id of each repeat, mapped to the id of the slot it repeats.
///
/// Only exact repeats, on purpose: the same day, the same exercise and every
/// target equal. A second bench with other sets or reps was planned by
/// someone, and those numbers exist nowhere else — deleting them is the
/// user's call. A slot in a superset is left alone too, because taking it out
/// would change who is paired with whom.
///
/// Shared by the database migration and the backup migration, so a restored
/// old backup ends up where the device itself did.
Map<int, int> repeatedPlanSlots(Iterable<Map<String, Object?>> slots) {
  final ordered = [...slots]
    ..sort((a, b) {
      final byPosition = _int(a['position']).compareTo(_int(b['position']));
      return byPosition != 0
          ? byPosition
          : _int(a['id']).compareTo(_int(b['id']));
    });

  final firstWith = <String, int>{};
  final repeats = <int, int>{};
  for (final slot in ordered) {
    final id = slot['id'];
    if (id is! int || slot['superset_group'] != null) continue;

    // Everything but where it stands in the day.
    final columns = slot.keys.where((c) => c != 'id' && c != 'position');
    final content = [
      for (final column in columns.toList()..sort()) '$column=${slot[column]}',
    ].join('|');
    final first = firstWith.putIfAbsent(content, () => id);
    if (first != id) repeats[id] = first;
  }
  return repeats;
}

int _int(Object? value) => value is int ? value : 0;
