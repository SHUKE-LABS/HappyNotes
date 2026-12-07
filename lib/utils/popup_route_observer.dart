import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Tracks the popup routes currently managed by a navigator.
class PopupRouteObserver extends NavigatorObserver {
  final ValueNotifier<bool> _hasOpenPopup = ValueNotifier<bool>(false);
  final Set<Route<dynamic>> _openPopupRoutes = <Route<dynamic>>{};

  /// Whether at least one popup route is currently open.
  ValueListenable<bool> get hasOpenPopup => _hasOpenPopup;

  void _addPopupRoute(Route<dynamic>? route) {
    if (route is! PopupRoute<dynamic>) return;
    if (_openPopupRoutes.add(route)) {
      _hasOpenPopup.value = true;
    }
  }

  void _removePopupRoute(Route<dynamic>? route) {
    if (route is! PopupRoute<dynamic>) return;
    if (_openPopupRoutes.remove(route)) {
      _hasOpenPopup.value = _openPopupRoutes.isNotEmpty;
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _addPopupRoute(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _removePopupRoute(route);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    _removePopupRoute(route);
  }

  @override
  void didReplace({
    Route<dynamic>? newRoute,
    Route<dynamic>? oldRoute,
  }) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    _removePopupRoute(oldRoute);
    _addPopupRoute(newRoute);
  }

  /// Clears routes from a navigator that was discarded without callbacks.
  void reset() {
    _openPopupRoutes.clear();
    _hasOpenPopup.value = false;
  }
}

/// The observer used by the app navigator and the default for popup-aware UI.
final popupRouteObserver = PopupRouteObserver();
