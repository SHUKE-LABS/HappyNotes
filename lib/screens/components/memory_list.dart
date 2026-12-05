import 'package:flutter/material.dart';
import '../../entities/note.dart';
import '../../screens/memories/memories_on_day.dart';
import '../../utils/timezone_helper.dart';
import 'memory_list_item.dart';
import '../../l10n/localizations.dart';
import '../../theme/happy_colors.dart';

class MemoryList extends StatelessWidget {
  final List<Note> notes;
  final Future<void> Function()? onRefresh;

  const MemoryList({
    Key? key,
    required this.notes,
    this.onRefresh,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: TimezoneHelper.readiness,
      builder: (context, _) => _buildList(context),
    );
  }

  Widget _buildList(BuildContext context) {
    // Group notes by date
    final notesByDate = <String, List<Note>>{};
    for (var note in notes) {
      final dateKey = note.createdDate;
      notesByDate[dateKey] = notesByDate[dateKey] ?? [];
      notesByDate[dateKey]!.add(note);
    }

    return RefreshIndicator(
      onRefresh: onRefresh ?? () async {},
      child: ListView.builder(
        itemCount: notesByDate.keys.length,
        itemBuilder: (context, index) {
          final dateKey = notesByDate.keys.elementAt(index);
          final dayNotes = notesByDate[dateKey]!;
          final date = DateTime.parse(dateKey);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Date header
              GestureDetector(
                onTap: () => _navigateToMemoriesOnDay(context, date),
                child: Container(
                  color: happyColors(context).accentSoft,
                  padding: const EdgeInsets.symmetric(
                      vertical: 8.0, horizontal: 16.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _formatDate(context, date),
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w900,
                              fontSize: 16,
                              color: happyColors(context).ink,
                            ),
                      ),
                      const Icon(Icons.arrow_forward_ios),
                    ],
                  ),
                ),
              ),
              // List of notes for that date with dividers
              ...dayNotes.asMap().entries.map((entry) {
                final note = entry.value;
                return GestureDetector(
                  onTap: () => _navigateToMemoriesOnDay(context, date),
                  child: Column(
                    children: [
                      MemoryListItem(
                        note: note,
                        onTap: () => _navigateToMemoriesOnDay(context, date),
                      ),
                      if (entry.key < dayNotes.length - 1)
                        const Divider(
                          height: 1,
                          thickness: 1,
                          indent: 16,
                          endIndent: 16,
                        ),
                    ],
                  ),
                );
              }).toList(),
            ],
          );
        },
      ),
    );
  }

  void _navigateToMemoriesOnDay(BuildContext context, DateTime date) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MemoriesOnDay(date: date),
      ),
    );
  }

  String _formatDate(BuildContext context, DateTime date) {
    final l10n = context.l10n;
    final now = DateTime.now();
    final difference = now.difference(date);
    if (difference.inDays >= 365) {
      final years = (difference.inDays / 365).round();
      return l10n.yearsAgo(years);
    } else if (difference.inDays >= 30) {
      final months = (difference.inDays / 30).round();
      return l10n.monthsAgo(months);
    } else if (difference.inDays >= 7) {
      final weeks = difference.inDays ~/ 7;
      return l10n.weeksAgo(weeks);
    } else if (difference.inDays >= 1) {
      return l10n.daysAgo(difference.inDays);
    } else {
      return l10n.today;
    }
  }
}
