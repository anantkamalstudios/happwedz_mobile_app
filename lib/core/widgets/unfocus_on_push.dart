import 'package:flutter/material.dart';

/// Drops text-field focus whenever a route opens on top of the current one.
///
/// Flutter remembers which field was focused when a date picker, dialog,
/// bottom sheet or page opens, and focuses it again when that route closes —
/// so picking a date brought the keyboard straight back up over the form
/// (and the next tap landed on a key). Unfocusing at push time clears that
/// memory for the page underneath; the new route still focuses its own
/// autofocus fields as usual.
class UnfocusOnPushObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute == null) return; // the app's first route
    final focused = FocusManager.instance.primaryFocus;
    // Only a real field: unfocusing a scope node would clear the
    // navigator's own route-focus history.
    if (focused != null && focused is! FocusScopeNode) focused.unfocus();
  }
}
