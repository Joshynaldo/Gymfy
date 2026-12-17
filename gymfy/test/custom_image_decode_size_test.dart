// A custom exercise's picture is whatever the camera wrote — the picker does
// not resize it, because that would flatten an animated GIF into one frame. So
// the screens that show it have to decode it at the size they draw it at.
// Decoded at full size, a 12 MP photo is about 48 MB of bitmap uploaded during
// the push into the detail screen, and it pushes the library's thumbnails out
// of the image cache on the way.

import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymfy/features/exercises/data/exercise_repository.dart';
import 'package:gymfy/features/exercises/screens/exercise_detail_screen.dart';
import 'package:gymfy/features/exercises/screens/exercise_form_screen.dart';
import 'package:gymfy/shared/database/app_database.dart';
import 'package:gymfy/shared/models/muscle_ids.dart';

import 'support/default_accent.dart';

void main() {
  late AppDatabase db;
  late ProviderContainer container;
  late Directory temp;
  late String imagePath;
  late String exerciseId;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        ...defaultDisplayOverrides,
      ],
    );
    temp = Directory.systemTemp.createTempSync('gymfy_decode_size');
    // The bytes never get decoded here — the test is about what the screen
    // asks the decoder for, not about what comes back.
    imagePath = '${temp.path}/photo.jpg';
    File(imagePath).writeAsBytesSync(const [0xff, 0xd8, 0xff]);

    final repo = ExerciseRepository(db);
    exerciseId = await repo.createCustom(
      name: 'Cable Fly',
      isPlateLoaded: false,
      muscleIds: const [MuscleId.chest],
    );
    await repo.updateCustom(
      id: exerciseId,
      name: 'Cable Fly',
      isPlateLoaded: false,
      muscleIds: const [MuscleId.chest],
      imagePath: imagePath,
    );
  });

  tearDown(() async {
    // The streams the screen was watching go first: closing the database
    // under them waits on queries that will never be answered.
    container.dispose();
    await db.close();
    temp.deleteSync(recursive: true);
  });

  /// A phone-shaped view: 1080 physical pixels across.
  void phone(WidgetTester tester, {double height = 2340}) {
    tester.view.physicalSize = Size(1080, height);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
  }

  Future<void> pump(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: screen),
      ),
    );
    // A real database, so the row arrives asynchronously.
    await tester.runAsync(() => pumpEventQueue());
    await tester.pump();
  }

  /// What the custom picture under [within] asks the decoder for.
  ImageProvider<Object> requestedBy(WidgetTester tester, Finder within) {
    final images = tester.widgetList<Image>(
      find.descendant(of: within, matching: find.byType(Image)),
    );
    return images.single.image;
  }

  void expectScreenSized(ImageProvider<Object> provider) {
    expect(provider, isA<ResizeImage>());
    final resized = provider as ResizeImage;
    // The screen's width in physical pixels: the picture is never drawn wider
    // than that, so nothing it would show is lost.
    expect(resized.width, 1080);
    expect(resized.imageProvider, isA<FileImage>());
    expect((resized.imageProvider as FileImage).file.path, imagePath);
  }

  testWidgets('the detail screen decodes it at screen size', (tester) async {
    phone(tester);
    await pump(tester, ExerciseDetailScreen(exerciseId: exerciseId));

    expectScreenSized(requestedBy(tester, find.byType(Hero)));
  });

  testWidgets('so does the edit form', (tester) async {
    // Tall enough that the picture, at the bottom of the form, is built.
    phone(tester, height: 8000);
    await pump(tester, ExerciseFormScreen(exerciseId: exerciseId));

    expectScreenSized(requestedBy(tester, find.byType(ExerciseFormScreen)));
  });
}
