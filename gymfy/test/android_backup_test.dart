import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Android's own backup is OFF for Gymfy, on the phone and on the watch.
///
/// Android backs up every app that does not opt out: to the user's Google
/// account (when device backup is on), and again into the copy it makes when
/// a new phone is set up from the old one. The privacy policy promises
/// neither happens — "nothing is backed up for you", and moving phones goes
/// through a Gymfy backup file. That promise lives in the manifest, not in
/// Dart code, so nothing else would notice if it went.
///
/// It is also the better behaviour on its own terms. Android stops the whole
/// cloud backup once an app holds more than 25 MB, which progress photos
/// reach quickly, and a restore would bring back settings that are meant to
/// belong to one phone only (the Health Connect switches).
void main() {
  for (final module in const ['app', 'wear']) {
    group('the $module module opts out of Android backup', () {
      final manifest = File(
        'android/$module/src/main/AndroidManifest.xml',
      ).readAsStringSync();

      test('allowBackup is false', () {
        // Covers Android 11 and below, and Google-account backup on 12+.
        expect(manifest, contains('android:allowBackup="false"'));
      });

      test('the data extraction rules exclude everything', () {
        // From Android 12, allowBackup="false" no longer stops the copy to a
        // new phone (device transfer). Only the data extraction rules do.
        expect(
          manifest,
          contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
        );
        final rules = File(
          'android/$module/src/main/res/xml/data_extraction_rules.xml',
        ).readAsStringSync();

        for (final section in const ['cloud-backup', 'device-transfer']) {
          final body = RegExp(
            '<$section[^>]*>(.*?)</$section>',
            dotAll: true,
          ).firstMatch(rules)?.group(1);
          expect(body, isNotNull, reason: '<$section> is missing');
          // An <include> would switch backup back on for what it names.
          expect(body, isNot(contains('<include')), reason: section);
          for (final domain in const [
            'root',
            'file',
            'database',
            'sharedpref',
            'external',
            'device_root',
            'device_file',
            'device_database',
            'device_sharedpref',
          ]) {
            expect(
              body,
              contains('<exclude domain="$domain" path="." />'),
              reason: '$section does not exclude $domain',
            );
          }
        }
      });
    });
  }
}
