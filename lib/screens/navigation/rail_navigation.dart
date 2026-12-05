import 'package:flutter/material.dart';
import '../../l10n/localizations.dart';
import '../../theme/happy_colors.dart';

class RailNavigation extends StatelessWidget {
  final int selectedIndex;
  final Function(int) onDestinationSelected;

  const RailNavigation({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
  });

  @override
  Widget build(BuildContext context) {
    final accent = happyColors(context).accent;
    return NavigationRail(
      selectedIndex: selectedIndex,
      onDestinationSelected: onDestinationSelected,
      labelType: NavigationRailLabelType.all,
      destinations: [
        NavigationRailDestination(
          icon: Icon(Icons.collections_outlined),
          selectedIcon: Icon(Icons.collections_outlined, color: accent),
          label: Text(context.l10n.notes),
        ),
        NavigationRailDestination(
          icon: Icon(Icons.calendar_today),
          selectedIcon: Icon(Icons.calendar_today, color: accent),
          label: Text(context.l10n.memories),
        ),
        NavigationRailDestination(
          icon: Icon(Icons.search),
          selectedIcon: Icon(Icons.search, color: accent),
          label: Text(context.l10n.search),
        ),
        NavigationRailDestination(
          icon: Icon(Icons.tag),
          selectedIcon: Icon(Icons.tag, color: accent),
          label: Text(context.l10n.tags),
        ),
        NavigationRailDestination(
          icon: Icon(Icons.settings),
          selectedIcon: Icon(Icons.settings, color: accent),
          label: Text(context.l10n.settings),
        ),
      ],
    );
  }
}
