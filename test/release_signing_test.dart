import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Upload signing and the tag workflow (M8 plan step 14 and 15, decision
/// record 0010). The workflow can only run for real on a tag, so these
/// tests keep its safeguards from being edited away.
void main() {
  String read(String path) => File(path).readAsStringSync();

  test('release builds use the upload key only when one is given, and '
      'otherwise keep the debug key', () {
    final gradle = read('android/app/build.gradle.kts');
    expect(gradle, contains('rootProject.file("key.properties")'));
    for (final variable in [
      'SAHAI_UPLOAD_STORE_FILE',
      'SAHAI_UPLOAD_STORE_PASSWORD',
      'SAHAI_UPLOAD_KEY_ALIAS',
      'SAHAI_UPLOAD_KEY_PASSWORD',
    ]) {
      expect(gradle, contains(variable));
    }
    expect(gradle, contains('signingConfigs.getByName("upload")'));
    expect(gradle, contains('signingConfigs.getByName("debug")'));
    // A named keystore with a missing password fails the build.
    expect(gradle, contains('error("Upload signing:'));
  });

  test('the keystore and its passwords are never committed', () {
    final ignored = read('.gitignore').split('\n').map((l) => l.trim());
    expect(ignored, containsAll(['*.jks', '*.keystore', 'key.properties']));
  });

  test('the release workflow runs only on version tags, checks the tag, '
      'and refuses a debug-signed build', () {
    final release = read('.github/workflows/release.yml');
    expect(release, contains('tags: ["v*"]'));
    expect(release, isNot(contains('pull_request')));
    expect(release, contains('must be on main'));
    expect(release, contains("doesn't match pubspec.yaml"));
    expect(release, contains('flutter test'));
    expect(release, contains('CN=Android Debug'));
    expect(release, contains('android.permission.(INTERNET'));
    // The keystore lives outside the checkout and is removed at the end.
    expect(release, contains(r'$RUNNER_TEMP/upload.jks'));
    expect(release, contains('if: always()'));
    expect(release, contains('rm -f'));
  });

  test('PR checks never see the signing secrets', () {
    final ci = read('.github/workflows/ci.yml');
    expect(ci, isNot(contains('secrets.')));
    expect(ci, contains('contents: read'));
    expect(ci, isNot(contains('contents: write')));
  });
}
