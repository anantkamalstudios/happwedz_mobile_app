/// "Back to Home" from anywhere in the app.
///
/// Client report (2026-12-11): from the Wishlist, Explore by Category and
/// More screens there was no way back to Home except the bottom bar, and
/// Explore by Category opened from Home hid the bottom bar entirely.
///
/// [AppTabs.goHome] closes every screen above the tab shell and asks the
/// shell (`BottomBars` in HomeScreen.dart) to show its Home tab.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class AppTabs {
  AppTabs._();

  static const int home = 0;

  /// The tab the shell should switch to. -1 is "no request"; every request
  /// passes through it, so asking for Home twice still notifies twice.
  static final ValueNotifier<int> _requests = ValueNotifier<int>(-1);

  static ValueListenable<int> get requests => _requests;

  static void goHome(BuildContext context) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    _requests.value = -1;
    _requests.value = home;
  }
}

/// A house icon that takes the user to the Home tab.
class HomeIconButton extends StatelessWidget {
  const HomeIconButton({super.key, this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Home',
      icon: Icon(Icons.home_rounded, color: color),
      onPressed: () => AppTabs.goHome(context),
    );
  }
}
