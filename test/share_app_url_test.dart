import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_wedz/core/services/update_service.dart';

/// "Share App" in More sends the store link for the platform the app runs
/// on (2026-12-14): iPhone users used to share the Play Store link.
void main() {
  const appId = 'com.happy.happy_wedz';

  test('iOS shares the App Store listing', () {
    expect(
      UpdateService.shareUrl(appId, platform: TargetPlatform.iOS),
      'https://apps.apple.com/in/app/id6756042192',
    );
  });

  test('Android shares the Play Store listing', () {
    expect(
      UpdateService.shareUrl(appId, platform: TargetPlatform.android),
      'https://play.google.com/store/apps/details?id=com.happy.happy_wedz',
    );
  });

  test('App Store id is the live HappyWedz listing', () {
    expect(kAppStoreId, '6756042192');
  });
}
