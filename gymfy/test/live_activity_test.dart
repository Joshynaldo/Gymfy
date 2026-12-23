// The iPhone's Live Activity: the parts of it that can be checked without a
// Mac.
//
// Nothing here compiles or runs Swift. What it does guard is what fails
// *silently* on an iPhone: a field Dart sends under one name and Swift reads
// under another, a command no handler knows, a file that is in the folder but
// not in the Xcode project, or a missing Info.plist key that makes iOS refuse
// to start the activity at all.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gymfy/features/wear/data/wear_bridge.dart';
import 'package:gymfy/features/workout_notification/data/workout_notification.dart';

String _read(String path) =>
    File(path).readAsStringSync().replaceAll('\r\n', '\n');

void main() {
  final channel = _read('ios/Runner/LiveActivityChannel.swift');
  final attributes = _read('ios/LiveActivity/WorkoutActivityAttributes.swift');
  final intent = _read('ios/LiveActivity/WorkoutCommandIntent.swift');
  final view = _read('ios/LiveActivity/WorkoutLiveActivity.swift');
  final project = _read('ios/Runner.xcodeproj/project.pbxproj');
  final appPlist = _read('ios/Runner/Info.plist');

  group('Dart and Swift agree', () {
    test('on the channel and its methods', () {
      expect(channel, contains('"${WearBridge.channel.name}"'));
      for (final method in const [
        WorkoutNotificationBridge.showMethod,
        WorkoutNotificationBridge.clearMethod,
        WorkoutNotificationBridge.liveStatusMethod,
        WorkoutNotificationBridge.openLiveSettingsMethod,
      ]) {
        // Twice: once for iOS 17 and later, and once for the iPhones before
        // it, which have to be answered too.
        expect('"$method"'.allMatches(channel), hasLength(2), reason: method);
      }
      expect(
        channel,
        contains('invokeMethod("${WearBridge.commandMethod}"'),
        reason: 'the way a button comes back',
      );
    });

    test('on every field, together with Android', () {
      final dart = _read(
        'lib/features/workout_notification/data/workout_notification.dart',
      );
      final start = dart.indexOf('showMethod, {');
      final sent = {
        for (final match in RegExp(
          r"'(\w+)':",
        ).allMatches(dart.substring(start, dart.indexOf('})', start))))
          match.group(1)!,
      };
      final swift = {
        for (final match in RegExp(
          r'(?:text|number)\("(\w+)"|fields\["(\w+)"\]',
        ).allMatches(attributes))
          match.group(1) ?? match.group(2)!,
      };
      final kotlin = {
        for (final match in RegExp(r'fields\["(\w+)"\]').allMatches(
          _read(
            'android/app/src/main/kotlin/de/kopten/gymfy/WorkoutNotification.kt',
          ),
        ))
          match.group(1)!,
      };

      expect(swift, isNotEmpty);
      expect(sent, containsAll(swift), reason: 'read but never sent');
      expect(
        swift.union(kotlin),
        sent,
        reason: 'sent, and read by neither side',
      );
    });

    test('on the commands the rest buttons send', () {
      expect(intent, contains('addThirty = "${WearBridge.commandAddThirty}"'));
      expect(intent, contains('skipRest = "${WearBridge.commandSkipRest}"'));
      // "Log set" sends what Dart built, unread.
      expect(view, contains('command: workout.state.logCommand'));
    });

    test('on the words for the live status', () {
      final answers = {
        for (final match in RegExp(
          r'"(on|off|unsupported|unknown)"',
        ).allMatches(channel))
          match.group(1)!,
      };
      // An iPhone always knows.
      expect(answers, {
        for (final status in LiveDisplayStatus.values)
          if (status != LiveDisplayStatus.unknown) status.name,
      });
    });
  });

  group('the Live Activity', () {
    test('holds no words of its own, so it speaks the app\'s language', () {
      // Fallbacks for a field that did not arrive live with the state. A
      // literal in the view would be English on a German iPhone.
      final literals = {
        for (final match in RegExp(
          r'"([^"]*)"',
        ).allMatches(view.replaceAll(RegExp(r'//.*'), '')))
          match.group(1)!,
      };
      expect(literals, {'dumbbell.fill', '+30 s'});
    });

    test('takes its colour from the app, never from a constant', () {
      expect(view, contains('Color(argb: state.accent)'));
      expect(view, isNot(contains('Color(red:')));
      expect(view, isNot(matches(RegExp(r'0x[0-9A-Fa-f]{6,8}\b'))));
    });

    test('uses no push, which would need a server', () {
      expect(channel, contains('pushType: nil'));
      expect(
        appPlist,
        isNot(contains('NSSupportsLiveActivitiesFrequentUpdates')),
      );
      expect(appPlist, isNot(contains('remote-notification')));
      expect(File('ios/Runner/Runner.entitlements').existsSync(), isFalse);
    });

    test('is allowed to start', () {
      expect(
        appPlist,
        matches(RegExp(r'<key>NSSupportsLiveActivities</key>\s*<true/>')),
      );
    });

    test('is behind a version check everywhere the app itself compiles', () {
      // The app runs from iOS 14 on, the extension from 17. A type without
      // the check fails the build; a call without it would crash.
      for (final (name, source) in [
        ('attributes', attributes),
        ('intent', intent),
        ('channel', channel),
      ]) {
        for (final match in RegExp(
          r'^(?:struct|extension|final class|enum) (Workout\w+).*$',
          multiLine: true,
        ).allMatches(source)) {
          final type = match.group(1)!;
          // Two plain strings, usable anywhere.
          if (type == 'WorkoutCommand') continue;
          final above = source
              .substring(0, match.start)
              .trimRight()
              .split('\n');
          expect(
            above.reversed.takeWhile((line) => line.startsWith('@')),
            contains('@available(iOS 17.0, *)'),
            reason: '$type in $name',
          );
        }
      }
    });
  });

  group('the Xcode project', () {
    /// The object that starts with [id], up to its closing brace.
    String object(String id) {
      final start = project.indexOf(
        RegExp('^\t\t$id .*= \\{', multiLine: true),
      );
      expect(start, isNot(-1), reason: 'no object $id');
      return project.substring(start, project.indexOf('\n\t\t};', start));
    }

    /// The files a target compiles.
    Set<String> sourcesOf(String target) {
      final native = RegExp(
        '^\t\t([0-9A-F]{24}) /\\* $target \\*/ = \\{\n\t\t\tisa = PBXNativeTarget',
        multiLine: true,
      ).firstMatch(project);
      expect(native, isNotNull, reason: 'no target $target');
      final phase = RegExp(
        r'([0-9A-F]{24}) /\* Sources \*/',
      ).firstMatch(object(native!.group(1)!))!.group(1)!;
      return {
        for (final match in RegExp(
          r'/\* (\S+) in Sources \*/',
        ).allMatches(object(phase)))
          match.group(1)!,
      };
    }

    test('refers to nothing that is not in it', () {
      // A dangling id is what makes Xcode call the project damaged and
      // refuse to open it at all.
      final defined = {
        for (final match in RegExp(
          r'^\t\t([0-9A-F]{24}) .*= \{',
          multiLine: true,
        ).allMatches(project))
          match.group(1)!,
      };
      final used = {
        for (final match in RegExp(r'\b[0-9A-F]{24}\b').allMatches(project))
          match.group(0)!,
      };
      expect(used.difference(defined), isEmpty);
      expect('{'.allMatches(project).length, '}'.allMatches(project).length);
      expect('('.allMatches(project).length, ')'.allMatches(project).length);
    });

    test('compiles every Swift file, the shared ones into both targets', () {
      const shared = {
        'WorkoutActivityAttributes.swift',
        'WorkoutCommandIntent.swift',
      };
      Set<String> swiftIn(String folder) => {
        for (final file in Directory(folder).listSync().whereType<File>())
          if (file.path.endsWith('.swift')) file.uri.pathSegments.last,
      };

      final extension = swiftIn('ios/LiveActivity');
      expect(extension, containsAll(shared));
      expect(sourcesOf('GymfyLiveActivity'), extension);
      expect(
        sourcesOf('Runner').where((name) => name.endsWith('.swift')).toSet(),
        swiftIn('ios/Runner').union(shared),
      );
    });

    test('puts the extension into the app, ahead of the script phases', () {
      // Behind them, Xcode reports a dependency cycle and builds nothing.
      final runner = object('97C146ED1CF9000F007C117D');
      final embed = runner.indexOf('/* Embed Foundation Extensions */');
      expect(embed, isNot(-1));
      expect(embed, lessThan(runner.indexOf('/* Run Script */')));
      expect(embed, lessThan(runner.indexOf('/* Thin Binary */')));
      expect(runner, contains('/* PBXTargetDependency */'));
      expect(
        project,
        contains(
          '/* GymfyLiveActivity.appex in Embed Foundation Extensions */',
        ),
      );
    });

    test('gives the extension an id under the app\'s, and its version', () {
      // Apple rejects an extension whose id does not start with the app's,
      // or whose version is not the app's.
      final ids = {
        for (final match in RegExp(
          r'PRODUCT_BUNDLE_IDENTIFIER = (\S+);',
        ).allMatches(project))
          match.group(1)!,
      };
      expect(ids, {
        'de.kopten.gymfy',
        'de.kopten.gymfy.LiveActivity',
        'de.kopten.gymfy.RunnerTests',
      });
      expect(
        'PRODUCT_BUNDLE_IDENTIFIER = de.kopten.gymfy.LiveActivity;'.allMatches(
          project,
        ),
        hasLength(3),
        reason: 'Debug, Release and Profile',
      );

      final plist = _read('ios/LiveActivity/Info.plist');
      expect(
        plist,
        matches(
          RegExp(
            r'<key>CFBundleShortVersionString</key>\s*'
            r'<string>\$\(FLUTTER_BUILD_NAME\)</string>',
          ),
        ),
      );
      expect(
        plist,
        matches(
          RegExp(
            r'<key>CFBundleVersion</key>\s*'
            r'<string>\$\(FLUTTER_BUILD_NUMBER\)</string>',
          ),
        ),
      );
      expect(plist, contains('com.apple.widgetkit-extension'));
      // The two variables come from here, so the extension has to read it.
      expect(
        RegExp(
          r'baseConfigurationReference = \w+ /\* Generated\.xcconfig \*/;',
        ).allMatches(project),
        hasLength(3),
      );
    });
  });
}
