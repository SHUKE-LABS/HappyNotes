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
    final colors = happyColors(context);
    final labelStyle = (Theme.of(context).textTheme.labelSmall ??
            const TextStyle(fontFamily: 'Nunito'))
        .copyWith(
      fontFamily: 'Nunito',
      fontSize: 10,
      height: 1,
      fontWeight: FontWeight.w700,
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(right: BorderSide(color: colors.line)),
      ),
      child: NavigationRail(
        selectedIndex: selectedIndex,
        onDestinationSelected: onDestinationSelected,
        backgroundColor: colors.surface,
        selectedIconTheme: IconThemeData(color: colors.accent, size: 22),
        unselectedIconTheme: IconThemeData(color: colors.muted, size: 22),
        selectedLabelTextStyle: labelStyle.copyWith(color: colors.accent),
        unselectedLabelTextStyle: labelStyle.copyWith(color: colors.muted),
        labelType: NavigationRailLabelType.all,
        useIndicator: false,
        destinations: [
          NavigationRailDestination(
            icon: const Icon(Icons.description_outlined),
            selectedIcon: const Icon(Icons.description_outlined),
            label: Text(context.l10n.notes),
          ),
          NavigationRailDestination(
            icon: const Icon(Icons.calendar_month_outlined),
            selectedIcon: const Icon(Icons.calendar_month_outlined),
            label: Text(context.l10n.memories),
          ),
          NavigationRailDestination(
            icon: const Icon(Icons.search),
            selectedIcon: const Icon(Icons.search),
            label: Text(
              context.l10n.search,
              key: const ValueKey<String>('e2e-nav-search'),
            ),
          ),
          NavigationRailDestination(
            icon: const Icon(Icons.sell_outlined),
            selectedIcon: const Icon(Icons.sell_outlined),
            label: Text(context.l10n.tags),
          ),
          NavigationRailDestination(
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: const Icon(Icons.settings_outlined),
            label: Text(context.l10n.settings),
          ),
        ],
      ),
    );
  }
}
