import 'package:flutter/widgets.dart';

/// Keeps track of the popup routes (dialogs, menus, sheets) open in the app.
///
/// On the website, embedded frames such as the document editor sit above
/// Flutter's own layers and would catch the clicks meant for a dialog drawn
/// over them; they listen to [top] and stop taking clicks while one is open.
/// Add one tracker to each navigator (the router and each shell route).
class PopupRouteTracker extends NavigatorObserver {
  static final _open = <Route<dynamic>>[];

  /// The popup route on top, or null when none is open.
  static final top = ValueNotifier<Route<dynamic>?>(null);

  static void _changed() => top.value = _open.isEmpty ? null : _open.last;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute) {
      _open.add(route);
      _changed();
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_open.remove(route)) _changed();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_open.remove(route)) _changed();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final removed = oldRoute != null && _open.remove(oldRoute);
    if (newRoute is PopupRoute) _open.add(newRoute);
    if (removed || newRoute is PopupRoute) _changed();
  }
}
