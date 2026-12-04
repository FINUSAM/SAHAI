import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The launcher icon and start-up screens are Android XML (M8 frames 1 to
/// 5). What they look like is the owner's check on the phones (AT-124);
/// these tests make sure the pieces stay wired together.
void main() {
  const res = 'android/app/src/main/res';
  String read(String path) => File('$res/$path').readAsStringSync();

  test('AT-124 the launcher icon has its background, foreground and '
      'monochrome layers', () {
    final icon = read('mipmap-anydpi-v26/ic_launcher.xml');
    expect(icon, contains('@color/ic_launcher_background'));
    expect(icon, contains('<foreground android:drawable="@drawable/'));
    expect(icon, contains('<monochrome android:drawable="@drawable/'));
    expect(read('values/colors.xml'), contains('#0F6469'));
    // Icon B: the tick circle and the S.
    final foreground = read('drawable/ic_launcher_foreground.xml');
    expect(foreground, contains('A26,26'));
    expect(foreground, contains('M67,41'));
    for (final density in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
      expect(File('$res/mipmap-$density/ic_launcher.png').existsSync(), isTrue);
    }
  });

  test('AT-124 the start-up screens show icon B and the wordmark on teal, '
      'in light and dark mode', () {
    for (final folder in ['values-v31', 'values-night-v31']) {
      final styles = read('$folder/styles.xml');
      expect(styles, contains('<style name="LaunchTheme"'));
      expect(
        styles,
        contains(
          'android:windowSplashScreenBackground">@color/ic_launcher_background',
        ),
      );
      expect(
        styles,
        contains(
          'android:windowSplashScreenAnimatedIcon">@drawable/ic_launcher_foreground',
        ),
      );
      expect(
        styles,
        contains(
          'android:windowSplashScreenBrandingImage">@drawable/splash_branding',
        ),
      );
    }
    // Android stretches the branding image to 200 x 80 dp, so the wordmark
    // (174.4 x 40 dp) sits inside padding that makes up exactly that size.
    final branding = read('drawable/splash_branding.xml');
    expect(branding, contains('@drawable/wordmark'));
    expect(branding, contains('android:insetLeft="12.8dp"'));
    expect(branding, contains('android:insetRight="12.8dp"'));
    expect(branding, contains('android:insetTop="20dp"'));
    expect(branding, contains('android:insetBottom="20dp"'));
    for (final folder in ['drawable', 'drawable-v21']) {
      final background = read('$folder/launch_background.xml');
      expect(background, contains('@color/ic_launcher_background'));
      expect(background, contains('@drawable/wordmark'));
    }
    for (final folder in ['values', 'values-night']) {
      expect(
        read('$folder/styles.xml'),
        contains('android:windowBackground">@drawable/launch_background'),
      );
    }
    expect(read('drawable/wordmark.xml'), contains('<vector'));
  });
}
