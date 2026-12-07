import 'package:flutter/material.dart';
import '../utils/popup_route_observer.dart';

/// Hides a control and prevents interaction while a popup route is open.
class PopupVisibility extends StatelessWidget {
  final Widget child;
  final PopupRouteObserver? observer;

  const PopupVisibility({
    super.key,
    required this.child,
    this.observer,
  });

  @override
  Widget build(BuildContext context) {
    final routeObserver = observer ?? popupRouteObserver;
    return ValueListenableBuilder<bool>(
      valueListenable: routeObserver.hasOpenPopup,
      child: child,
      builder: (context, hasOpenPopup, child) {
        return IgnorePointer(
          ignoring: hasOpenPopup,
          child: AnimatedOpacity(
            opacity: hasOpenPopup ? 0 : 1,
            duration: const Duration(milliseconds: 150),
            child: child,
          ),
        );
      },
    );
  }
}
