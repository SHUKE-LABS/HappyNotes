import 'package:flutter/material.dart';
import '../../l10n/localizations.dart';

// Constants
const kSelectedItemColor = Colors.deepPurple;
const kUnselectedItemColor = Colors.grey;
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
    return BottomNavigationBar(
      currentIndex: currentIndex,
      selectedItemColor: kSelectedItemColor,
      unselectedItemColor: kUnselectedItemColor,
      type: BottomNavigationBarType.fixed,
      onTap: onTap,
      items: [
        BottomNavigationBarItem(
          icon: Icon(Icons.collections_outlined),
          label: context.l10n.notes,
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.calendar_today),
          label: context.l10n.memories,
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.search),
          label: context.l10n.search,
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.tag),
          label: context.l10n.tags,
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.settings),
          label: context.l10n.settings,
        ),
      ],
    );
  }
}
