// Which plan entries count as a pointless repeat of another one.
//
// The rule deletes rows from someone's plan, so what it must leave alone
// matters more than what it finds.

import 'package:flutter_test/flutter_test.dart';
import 'package:gymfy/shared/database/repeated_plan_slots.dart';

Map<String, Object?> _slot(
  int id, {
  int day = 1,
  String exercise = 'bench',
  int? position,
  int sets = 3,
  int reps = 10,
  double? percent,
  int? group,
}) => {
  'id': id,
  'day_id': day,
  'exercise_id': exercise,
  'position': position ?? id,
  'default_sets': sets,
  'default_reps': reps,
  'target_percent': percent,
  'superset_group': group,
};

void main() {
  test('an exact repeat points at the first one', () {
    expect(repeatedPlanSlots([_slot(1), _slot(2, exercise: 'row'), _slot(3)]), {
      3: 1,
    });
  });

  test('a third copy points at the first as well', () {
    expect(repeatedPlanSlots([_slot(1), _slot(2), _slot(3)]), {2: 1, 3: 1});
  });

  test('"first" is by place in the day, not by id', () {
    // Dragged to the top, the newer entry is the one a workout takes.
    expect(repeatedPlanSlots([_slot(1, position: 5), _slot(2, position: 0)]), {
      1: 2,
    });
  });

  test('other targets make it a different entry', () {
    expect(
      repeatedPlanSlots([
        _slot(1),
        _slot(2, sets: 5),
        _slot(3, reps: 5),
        _slot(4, percent: 80),
      ]),
      isEmpty,
    );
  });

  test('the same exercise on another day is no repeat', () {
    expect(repeatedPlanSlots([_slot(1), _slot(2, day: 2)]), isEmpty);
  });

  test('a superset is never touched', () {
    expect(
      repeatedPlanSlots([
        _slot(1, group: 1),
        _slot(2, exercise: 'row', group: 1),
        _slot(3, group: 1),
        _slot(4),
      ]),
      isEmpty,
    );
  });
}
