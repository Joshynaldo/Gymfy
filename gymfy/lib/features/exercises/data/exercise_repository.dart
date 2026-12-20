import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../shared/database/app_database.dart';
import '../../../shared/models/equipment.dart';
import '../../../shared/models/exercise.dart' show isBundledAsset;
import 'exercise_seed_data.dart';

part 'exercise_repository.g.dart';

/// Directory holding images the user picked for their own exercises.
///
/// Kept inside the app's own documents directory so it is backed up with the
/// app and removed when the app is uninstalled — the gallery original is never
/// touched, and the app never depends on it still being there.
Future<Directory> exerciseImageDir() async {
  final base = await getApplicationDocumentsDirectory();
  final dir = Directory('${base.path}/exercise_images');
  if (!dir.existsSync()) {
    await dir.create(recursive: true);
  }
  return dir;
}

/// Turns a display name into a stable id, e.g. "Cable Fly (Low)" -> "cable_fly_low".
///
/// Custom ids are prefixed so they can never collide with a built-in exercise —
/// if they did, the seed upsert would overwrite the user's exercise on the next
/// launch.
String slugifyExerciseName(String name) {
  final slug = name
      .toLowerCase()
      // Apostrophes are dropped, not turned into a separator: "Farmer's Walk"
      // should be `farmers_walk`, not `farmer_s_walk`. Straight and curly both,
      // since phone keyboards produce the curly one.
      .replaceAll(RegExp("['’]"), '')
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  return 'custom_${slug.isEmpty ? 'exercise' : slug}';
}

/// All database access for exercises lives here.
class ExerciseRepository {
  ExerciseRepository(this._db, {Future<Directory> Function()? imagesDir})
    : _imagesDir = imagesDir ?? exerciseImageDir;

  final AppDatabase _db;

  /// Where [saveImage] copies pictures to — [exerciseImageDir] on a phone.
  /// Injectable so tests can point it at a temporary directory instead of a
  /// real device path.
  final Future<Directory> Function() _imagesDir;

  /// Sets (or clears) the bar weight for one exercise, in kilograms.
  ///
  /// Null means "use the gym-wide default"; zero means there is no bar at all,
  /// which is the honest answer for a leg press or a hack squat.
  Future<void> setBarWeight(String exerciseId, double? barWeightKg) {
    return (_db.update(_db.exercises)..where((t) => t.id.equals(exerciseId)))
        .write(ExercisesCompanion(barWeightKg: Value(barWeightKg)));
  }

  /// Saves the user's note for an exercise, or clears it.
  ///
  /// Works on built-in exercises as well as custom ones, unlike [updateCustom]
  /// — and that is the point of the feature. The seat height you need is on
  /// the leg press, which nobody invented. It survives the launch upsert
  /// because `notes` is not one of the columns the seed companions carry.
  ///
  /// Blank input is stored as null rather than as "". They would read the same
  /// on screen, but only one of them means "there is no note here", and the UI
  /// decides whether to draw a heading from exactly that distinction. Trimmed
  /// on the way in, so a note of three spaces is no note.
  Future<void> setNotes(String exerciseId, String? notes) {
    final trimmed = notes?.trim();
    return (_db.update(
      _db.exercises,
    )..where((t) => t.id.equals(exerciseId))).write(
      ExercisesCompanion(
        notes: Value(trimmed == null || trimmed.isEmpty ? null : trimmed),
      ),
    );
  }

  /// Loads the built-in [exerciseSeedData] into the database.
  ///
  /// Idempotent: this is an upsert keyed on each exercise's `id`, so running
  /// it on every launch never creates duplicates, and editing the seed list
  /// updates the stored rows on the next launch.
  ///
  /// With a few hundred built-in exercises the upsert is not free — tens of
  /// milliseconds on an older phone, and it runs before the first frame. So
  /// it is skipped when the seed list is byte-for-byte what was written last
  /// time, which is every launch except the first one after an app update.
  /// [_seedFingerprint] is stored in `app_settings` once the batch has
  /// committed; a crash mid-seed leaves the old fingerprint and the next
  /// launch simply seeds again.
  ///
  /// Then [_retireDropped] tidies up after exercises that left the built-in
  /// list. That part runs on every launch, because a restored backup can
  /// bring old rows back while the fingerprint already matches.
  ///
  /// Custom exercises are untouched by this: their ids carry a `custom_` prefix
  /// that no seed row uses, so there is nothing for the upsert to conflict with.
  Future<void> seed() async {
    final fingerprint = _seedFingerprint();
    final stored = await (_db.select(
      _db.appSettings,
    )..where((s) => s.name.equals(_seedFingerprintKey))).getSingleOrNull();

    if (stored?.value != fingerprint) {
      await _db.batch((batch) {
        batch.insertAllOnConflictUpdate(_db.exercises, exerciseSeedData);
        batch.insert(
          _db.appSettings,
          AppSettingsCompanion.insert(
            name: _seedFingerprintKey,
            value: fingerprint,
          ),
          mode: InsertMode.insertOrReplace,
        );
      });
    }
    await _retireDropped();
  }

  static const _seedFingerprintKey = 'exercise_seed_fingerprint';

  /// Every id in [exerciseSeedData].
  static final Set<String> _seedIds = {
    for (final e in exerciseSeedData) e.id.value,
  };

  /// Deals with built-in rows that are no longer in [exerciseSeedData].
  ///
  /// The upsert only adds and updates, so without this an exercise taken off
  /// the list would stay in the library for good. One that was never used is
  /// deleted. One with anything pointing at it (logged sets, a session, a
  /// plan, a goal, a tested max, a rest length) is archived instead: it leaves
  /// the library and every picker, but history keeps its name, and nothing
  /// the user set up for it is lost. Goals, maxes and rest lengths would be
  /// deleted along with the exercise, which is why they count as well.
  ///
  /// A built-in row that is archived but back on the list is made active
  /// again. Users cannot archive built-ins, so only this method ever did.
  ///
  /// Usually this reads one column of a few hundred rows and writes nothing.
  Future<void> _retireDropped() async {
    final rows =
        await (_db.selectOnly(_db.exercises)
              ..addColumns([_db.exercises.id, _db.exercises.isArchived])
              ..where(_db.exercises.isCustom.equals(false)))
            .get();
    final dropped = <String>[];
    final revived = <String>[];
    for (final row in rows) {
      final id = row.read(_db.exercises.id)!;
      final archived = row.read(_db.exercises.isArchived)!;
      final seeded = _seedIds.contains(id);
      if (!seeded && !archived) dropped.add(id);
      if (seeded && archived) revived.add(id);
    }
    if (dropped.isEmpty && revived.isEmpty) return;

    await _db.transaction(() async {
      final used = dropped.isEmpty ? <String>{} : await _referencedIds();
      final archive = dropped.where(used.contains).toList();
      final delete = dropped.where((id) => !used.contains(id)).toList();

      // In slices: SQLite caps the number of `?` in one statement, and a
      // phone upgrading from the old 1,270-exercise library drops about 970.
      for (final slice in _slices(revived)) {
        await (_db.update(_db.exercises)..where((e) => e.id.isIn(slice))).write(
          const ExercisesCompanion(isArchived: Value(false)),
        );
      }
      for (final slice in _slices(archive)) {
        await (_db.update(_db.exercises)..where((e) => e.id.isIn(slice))).write(
          const ExercisesCompanion(isArchived: Value(true)),
        );
      }
      for (final slice in _slices(delete)) {
        await (_db.delete(_db.exercises)..where((e) => e.id.isIn(slice))).go();
      }
    });
  }

  /// Every exercise id something else in the database points at.
  Future<Set<String>> _referencedIds() async {
    final used = <String>{};
    Future<void> collect(
      TableInfo<Table, dynamic> table,
      GeneratedColumn<String> column,
    ) async {
      final rows = await (_db.selectOnly(
        table,
        distinct: true,
      )..addColumns([column])).get();
      for (final row in rows) {
        final id = row.read(column);
        if (id != null) used.add(id);
      }
    }

    await collect(_db.loggedSets, _db.loggedSets.exerciseId);
    await collect(_db.sessionExercises, _db.sessionExercises.exerciseId);
    await collect(_db.workoutExercises, _db.workoutExercises.exerciseId);
    await collect(_db.goals, _db.goals.exerciseId);
    await collect(_db.testedOneRms, _db.testedOneRms.exerciseId);
    await collect(_db.restTimers, _db.restTimers.exerciseId);
    return used;
  }

  static Iterable<List<String>> _slices(List<String> ids) sync* {
    for (var i = 0; i < ids.length; i += 500) {
      yield ids.sublist(i, i + 500 > ids.length ? ids.length : i + 500);
    }
  }

  /// A 64-bit FNV-1a hash over every column the seed writes.
  ///
  /// Hand-rolled rather than `hashCode`, which Dart does not promise is
  /// stable between runs. A changed entry changes the hash, so the next launch
  /// seeds again.
  static String _seedFingerprint() {
    var hash = 0xcbf29ce484222325;
    const prime = 0x100000001b3;
    void mix(String s) {
      for (final unit in s.codeUnits) {
        hash = (hash ^ unit) * prime;
      }
      hash = (hash ^ 0x1f) * prime;
    }

    for (final e in exerciseSeedData) {
      mix(e.id.value);
      mix(e.name.value);
      mix(e.equipment.present ? e.equipment.value : '');
      mix(e.muscleIds.value.join(','));
      mix(e.gifPath.present ? '${e.gifPath.value}' : '');
      mix(e.isPlateLoaded.present ? '${e.isPlateLoaded.value}' : '');
      mix(e.isTimed.present ? '${e.isTimed.value}' : '');
    }
    return hash.toUnsigned(64).toRadixString(16);
  }

  /// Streams the exercises a user should be offered — everything except the
  /// archived ones — ordered by name.
  ///
  /// The stream automatically re-emits whenever the exercises table changes, so
  /// any UI watching it updates itself with no manual refresh.
  Stream<List<Exercise>> watchActiveExercises() {
    final query = _db.select(_db.exercises)
      ..where((t) => t.isArchived.equals(false))
      ..orderBy([(t) => OrderingTerm(expression: t.name)]);
    return query.watch();
  }

  /// Streams every exercise, archived ones included.
  ///
  /// Only for looking up the *name* behind an id in historical data. A workout
  /// logged last month must still say "Cable Fly" after that exercise has been
  /// deleted, which is the whole reason archiving exists.
  Stream<List<Exercise>> watchEveryExercise() {
    final query = _db.select(_db.exercises)
      ..orderBy([(t) => OrderingTerm(expression: t.name)]);
    return query.watch();
  }

  /// Streams a single exercise by its id (null if it doesn't exist), updating
  /// automatically if that row changes.
  Stream<Exercise?> watchExercise(String id) {
    final query = _db.select(_db.exercises)..where((t) => t.id.equals(id));
    return query.watchSingleOrNull();
  }

  /// Copies a picked image into the app's own storage and returns its path.
  ///
  /// The gallery path we get from the picker is a temporary or external one:
  /// storing it directly would leave a broken image the moment the user tidies
  /// up their photos.
  ///
  /// Every save gets a name of its own rather than `<id>.<ext>`. Images are
  /// cached by path, so overwriting the old file in place left the detail
  /// screen and the edit form showing the previous picture until the app
  /// restarted — and a still mounted `Image` never even asks again, because
  /// its provider compares equal. A new path is a new cache key everywhere.
  /// The file it replaces is removed by [updateCustom].
  ///
  /// The id part is capped so the name stays well inside what a backup will
  /// carry (`isSafePhotoName`); a backup skips a longer name without a word.
  Future<String> saveImage(File source, {required String exerciseId}) async {
    final dir = await _imagesDir();
    final extension = source.path.split('.').last.toLowerCase();
    final stem = exerciseId.length > 80
        ? exerciseId.substring(0, 80)
        : exerciseId;
    String pathAt(int stamp) =>
        '${dir.path}/${stem}_${stamp.toRadixString(36)}.$extension';

    // Microseconds, and a nudge on the off chance two saves share one: the
    // only thing that matters is never landing on a path already in use.
    var stamp = DateTime.now().microsecondsSinceEpoch;
    while (File(pathAt(stamp)).existsSync()) {
      stamp++;
    }
    final target = pathAt(stamp);
    await source.copy(target);
    return target;
  }

  /// Creates a custom exercise and returns its new id.
  ///
  /// The id is derived from the name, with a numeric suffix if that slug is
  /// already taken — two exercises may legitimately share a name (a "Cable Fly"
  /// on two different machines), and refusing the second would be more annoying
  /// than helpful.
  Future<String> createCustom({
    required String name,
    required bool isPlateLoaded,
    required List<String> muscleIds,
    Equipment equipment = Equipment.other,
    String? imagePath,
  }) async {
    final id = await _uniqueId(slugifyExerciseName(name));

    await _db
        .into(_db.exercises)
        .insert(
          ExercisesCompanion.insert(
            id: id,
            name: name,
            muscleIds: muscleIds,
            gifPath: Value(imagePath),
            isPlateLoaded: Value(isPlateLoaded),
            equipment: Value(equipment.name),
            isCustom: const Value(true),
          ),
        );
    return id;
  }

  /// Applies edits to an existing custom exercise.
  ///
  /// The id deliberately does NOT follow a rename: it's referenced by every set
  /// ever logged, so changing it would orphan that history. The displayed name
  /// updates everywhere on its own, which is what the user actually wanted.
  ///
  /// A picture that was replaced or removed is deleted once the row no longer
  /// points at it. Each [saveImage] writes a new file, so without this every
  /// change of picture would leave the old one behind in app storage.
  Future<void> updateCustom({
    required String id,
    required String name,
    required bool isPlateLoaded,
    required List<String> muscleIds,
    Equipment equipment = Equipment.other,
    required String? imagePath,
  }) async {
    final previous = await (_db.select(
      _db.exercises,
    )..where((t) => t.id.equals(id))).getSingleOrNull();

    await (_db.update(_db.exercises)..where((t) => t.id.equals(id))).write(
      ExercisesCompanion(
        name: Value(name),
        muscleIds: Value(muscleIds),
        isPlateLoaded: Value(isPlateLoaded),
        equipment: Value(equipment.name),
        gifPath: Value(imagePath),
      ),
    );

    final oldPath = previous?.gifPath;
    if (oldPath != null && oldPath != imagePath) {
      // Cleanup after the edit has landed, so a file that will not go never
      // costs the user their changes.
      try {
        await _deleteImage(oldPath);
      } on FileSystemException catch (_) {
        // Left behind; harmless beyond the space it takes.
      }
    }
  }

  /// Whether this exercise appears in any logged set, any planned split day or
  /// any session's running order.
  Future<bool> hasHistory(String id) async {
    final logged =
        await (_db.select(_db.loggedSets)
              ..where((t) => t.exerciseId.equals(id))
              ..limit(1))
            .get();
    if (logged.isNotEmpty) return true;

    final planned =
        await (_db.select(_db.workoutExercises)
              ..where((t) => t.exerciseId.equals(id))
              ..limit(1))
            .get();
    if (planned.isNotEmpty) return true;

    // A session's running order references the exercise too (v26), even before
    // a set is logged for it — a free workout you added it to a minute ago.
    final inSession =
        await (_db.select(_db.sessionExercises)
              ..where((t) => t.exerciseId.equals(id))
              ..limit(1))
            .get();
    return inSession.isNotEmpty;
  }

  /// Removes a custom exercise, keeping any history it is part of.
  ///
  /// Returns true if the row was archived rather than deleted, so the UI can
  /// say which one happened instead of guessing.
  ///
  /// An exercise that has been logged or planned can't simply be deleted: past
  /// sessions reference it, and the database would reject the delete anyway.
  /// Archiving hides it everywhere a user picks an exercise while leaving the
  /// row intact for name lookups.
  Future<bool> deleteCustom(Exercise exercise) async {
    if (await hasHistory(exercise.id)) {
      await (_db.update(_db.exercises)..where((t) => t.id.equals(exercise.id)))
          .write(const ExercisesCompanion(isArchived: Value(true)));
      return true;
    }

    // Never used, so nothing to preserve. The row goes first; its image is
    // cleanup that must not block the delete if it fails.
    await (_db.delete(
      _db.exercises,
    )..where((t) => t.id.equals(exercise.id))).go();
    await _deleteImage(exercise.gifPath);
    return false;
  }

  Future<void> _deleteImage(String? path) async {
    if (path == null || isBundledAsset(path)) return;
    final file = File(path);
    if (file.existsSync()) {
      await file.delete();
    }
  }

  /// Finds a free id, appending `_2`, `_3`, … until one is unused.
  Future<String> _uniqueId(String base) async {
    var candidate = base;
    var suffix = 1;
    while (true) {
      final existing = await (_db.select(
        _db.exercises,
      )..where((t) => t.id.equals(candidate))).getSingleOrNull();
      if (existing == null) return candidate;
      suffix++;
      candidate = '${base}_$suffix';
    }
  }
}

/// App-wide access to the [ExerciseRepository].
@Riverpod(keepAlive: true)
ExerciseRepository exerciseRepository(Ref ref) {
  return ExerciseRepository(ref.watch(appDatabaseProvider));
}

/// The live list of pickable exercises (archived ones excluded), as an
/// `AsyncValue` (loading / error / data) the UI can react to.
///
/// Written as a manual `StreamProvider` (not code-generated) because its type
/// is Drift's generated `Exercise` class, which the Riverpod generator can't
/// emit in generated code.
final exerciseListProvider = StreamProvider<List<Exercise>>((ref) {
  return ref.watch(exerciseRepositoryProvider).watchActiveExercises();
});

/// Every exercise including archived ones — for resolving an id to a name in
/// historical data. Anywhere the user *chooses* an exercise wants
/// [exerciseListProvider] instead.
final allExercisesProvider = StreamProvider<List<Exercise>>((ref) {
  return ref.watch(exerciseRepositoryProvider).watchEveryExercise();
});

/// The live single exercise for a given id, as an `AsyncValue` (loading /
/// error / data), where the data can be null if no exercise has that id.
///
/// A `.family` provider so the detail screen can request one exercise by id.
/// Hand-written (not code-generated) for the same reason as
/// [exerciseListProvider]: it exposes Drift's generated `Exercise` type.
final exerciseProvider = StreamProvider.family<Exercise?, String>((ref, id) {
  return ref.watch(exerciseRepositoryProvider).watchExercise(id);
});
