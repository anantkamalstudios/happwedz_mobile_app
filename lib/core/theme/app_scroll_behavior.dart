import 'package:flutter/material.dart';

/// App-wide scroll feel.
///
/// Flutter's default on iOS/macOS is [BouncingScrollPhysics]: pulling past
/// the top drags the whole page down and shows the bare scaffold colour (a
/// white strip) above the hero. Clamping physics stops at the edge instead;
/// Android keeps its stretch overscroll effect, and screens that support
/// pull-to-refresh show the [RefreshIndicator] spinner in that gesture.
///
/// A widget that passes its own `physics:` still wins, so a screen that
/// really wants a bounce can opt back in.
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const ClampingScrollPhysics();
}

/// Physics for a scroll view under a [RefreshIndicator]: no bounce, and
/// always scrollable so a page shorter than the screen can still be pulled
/// down to refresh.
const ScrollPhysics kRefreshScrollPhysics = AlwaysScrollableScrollPhysics(
  parent: ClampingScrollPhysics(),
);
