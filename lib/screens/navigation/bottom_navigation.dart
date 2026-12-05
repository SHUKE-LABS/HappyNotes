import 'package:flutter/material.dart';
import '../../l10n/localizations.dart';
import '../../theme/happy_colors.dart';

// Constants
const int indexNotes = 0;
const int indexMemories = 1;
const int indexSearch = 2;
const int indexTags = 3;
const int indexSettings = 4;

// Remember to adjust rail_navigation.dart as well
// when you adjust the order of the menu items
class BottomNavigation extends StatelessWidget {
  final int currentIndex;
  final Function(int) onTap;

  const BottomNavigation({
    super.key,
    required this.currentIndex,
    required this.onTap,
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
        border: Border(top: BorderSide(color: colors.line)),
      ),
      child: BottomNavigationBar(
        currentIndex: currentIndex,
        backgroundColor: colors.surface,
        elevation: 0,
        selectedItemColor: colors.accent,
        unselectedItemColor: colors.muted,
        selectedLabelStyle: labelStyle.copyWith(color: colors.accent),
        unselectedLabelStyle: labelStyle.copyWith(color: colors.muted),
        selectedIconTheme: IconThemeData(color: colors.accent, size: 21),
        unselectedIconTheme: IconThemeData(color: colors.muted, size: 21),
        type: BottomNavigationBarType.fixed,
        showSelectedLabels: true,
        showUnselectedLabels: true,
        onTap: onTap,
        items: [
          BottomNavigationBarItem(
            icon: const Icon(Icons.description_outlined),
            label: context.l10n.notes,
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.calendar_month_outlined),
            label: context.l10n.memories,
          ),
          BottomNavigationBarItem(
            icon: const Icon(
              Icons.search,
              key: ValueKey<String>('e2e-nav-search'),
            ),
            label: context.l10n.search,
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.sell_outlined),
            label: context.l10n.tags,
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.settings_outlined),
            label: context.l10n.settings,
          ),
        ],
      ),
    );
  }
}
