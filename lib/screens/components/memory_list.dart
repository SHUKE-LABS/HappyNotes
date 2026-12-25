import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../entities/note.dart';
import '../../l10n/localizations.dart';
import '../../screens/memories/memories_on_day.dart';
import '../../theme/happy_colors.dart';
import '../../theme/happy_theme.dart';
import '../../utils/timezone_helper.dart';
import '../../widgets/sparrow.dart';
import 'memory_list_item.dart';

class MemoryList extends StatelessWidget {
  static const double _gap = 8;
  static const double _twoColumnWidth = 700;

  /// The height of the add button, its margin and some clear space.
  static const double _addButtonClearance = 80;

  final List<Note> notes;
  final Future<void> Function()? onRefresh;
  final DateTime Function()? now;

  const MemoryList({
    Key? key,
    required this.notes,
    this.onRefresh,
    this.now,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: TimezoneHelper.readiness,
      builder: (context, _) => _buildList(context),
    );
  }

  Widget _buildList(BuildContext context) {
    final notesByDate = <String, List<Note>>{};
    for (final note in notes) {
      final dateKey = note.createdDate;
      notesByDate.putIfAbsent(dateKey, () => <Note>[]).add(note);
    }

    final dateKeys = notesByDate.keys.toList();

    return RefreshIndicator(
      onRefresh: onRefresh ?? () async {},
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= _twoColumnWidth ? 2 : 1;
          return ListView.separated(
            padding: EdgeInsets.fromLTRB(
              12,
              4,
              12,
              _addButtonClearance + MediaQuery.paddingOf(context).bottom,
            ),
            itemCount: (dateKeys.length / columns).ceil(),
            separatorBuilder: (context, index) => const SizedBox(height: _gap),
            itemBuilder: (context, index) {
              if (columns == 1) {
                return _buildPostcard(context, dateKeys[index], notesByDate);
              }
              final first = index * 2;
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _buildPostcard(context, dateKeys[first], notesByDate),
                    ),
                    const SizedBox(width: _gap),
                    Expanded(
                      child: first + 1 < dateKeys.length
                          ? _buildPostcard(context, dateKeys[first + 1], notesByDate)
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildPostcard(
    BuildContext context,
    String dateKey,
    Map<String, List<Note>> notesByDate,
  ) {
    final date = DateTime.parse(dateKey);
    return MemoryPostcard(
      date: date,
      notes: notesByDate[dateKey]!,
      relativeLabel: _formatDate(context, date),
      onOpenDay: () => _navigateToMemoriesOnDay(context, date),
    );
  }

  void _navigateToMemoriesOnDay(BuildContext context, DateTime date) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MemoriesOnDay(date: date, now: now),
      ),
    );
  }

  String _formatDate(BuildContext context, DateTime date) {
    final l10n = context.l10n;
    final current = now?.call() ?? DateTime.now();
    final today = DateTime(current.year, current.month, current.day);
    final memoryDate = DateTime(date.year, date.month, date.day);
    final difference = today.difference(memoryDate);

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
    }
    return l10n.today;
  }
}

/// One day of memories. A tap anywhere on it opens the day.
class MemoryPostcard extends StatelessWidget {
  const MemoryPostcard({
    Key? key,
    required this.date,
    required this.notes,
    required this.relativeLabel,
    required this.onOpenDay,
  }) : super(key: key);

  final DateTime date;
  final List<Note> notes;
  final String relativeLabel;
  final VoidCallback onOpenDay;

  @override
  Widget build(BuildContext context) {
    final colors = happyColors(context);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onOpenDay,
      child: Container(
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(6),
          boxShadow: [
            BoxShadow(
              color: colors.ink.withValues(alpha: 0.10),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _AirmailStripe(),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _PostcardHeader(
                      date: date,
                      notes: notes,
                      relativeLabel: relativeLabel,
                    ),
                    for (final note in notes) ...[
                      const SizedBox(height: 4),
                      MemoryListItem(note: note),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The sparrow, the relative label and the date, with the note count at the
/// right. Large text moves the label and the date to lines of their own.
class _PostcardHeader extends StatelessWidget {
  const _PostcardHeader({
    required this.date,
    required this.notes,
    required this.relativeLabel,
  });

  static const double _height = 24;

  final DateTime date;
  final List<Note> notes;
  final String relativeLabel;

  @override
  Widget build(BuildContext context) {
    final colors = happyColors(context);
    final locale = Localizations.localeOf(context).toString();
    final isPrivate = notes.first.isPrivate;
    final labelStyle = Theme.of(context).textTheme.bodySmall?.copyWith(height: 1.2);
    final dayNoteCount = notes.fold<int>(
      0,
      (count, note) => count + (note.dayNoteCount ?? 1),
    );

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _height),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                // The sparrow draws itself larger than its size in dark mode.
                const SizedBox.square(
                  dimension: _height,
                  child: FittedBox(
                    child: Sparrow(pose: SparrowPose.happy, size: _height),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isPrivate ? colors.privateSoft : colors.accentSoft,
                    borderRadius: HappyTheme.pillRadius,
                  ),
                  child: Text(
                    relativeLabel,
                    style: labelStyle?.copyWith(
                      color: isPrivate ? colors.privateAccent : colors.accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  DateFormat.yMMMd(locale).format(date),
                  style: labelStyle?.copyWith(color: colors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            context.l10n.dayNoteCount(dayNoteCount),
            style: TextStyle(
              color: colors.muted,
              fontFamily: 'Space Mono',
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }
}

class _AirmailStripe extends StatelessWidget {
  const _AirmailStripe();

  @override
  Widget build(BuildContext context) {
    final colors = happyColors(context);
    return SizedBox(
      height: 4,
      child: Row(
        children: [
          for (var index = 0; index < 6; index++)
            Expanded(
              child: Container(
                color: index.isEven ? colors.accent : colors.privateAccent,
              ),
            ),
        ],
      ),
    );
  }
}
