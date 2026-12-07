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
import 'note_number_pill.dart';

class MemoryList extends StatelessWidget {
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

    return RefreshIndicator(
      onRefresh: onRefresh ?? () async {},
      child: ListView.builder(
        padding: const EdgeInsets.only(top: 4, bottom: 24),
        itemCount: notesByDate.length,
        itemBuilder: (context, index) {
          final dateKey = notesByDate.keys.elementAt(index);
          final dayNotes = notesByDate[dateKey]!;
          final date = DateTime.parse(dateKey);
          return _MemoryPostcard(
            date: date,
            notes: dayNotes,
            relativeLabel: _formatDate(context, date),
            onOpenDay: () => _navigateToMemoriesOnDay(context, date),
          );
        },
      ),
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

class _MemoryPostcard extends StatelessWidget {
  const _MemoryPostcard({
    required this.date,
    required this.notes,
    required this.relativeLabel,
    required this.onOpenDay,
  });

  final DateTime date;
  final List<Note> notes;
  final String relativeLabel;
  final VoidCallback onOpenDay;

  @override
  Widget build(BuildContext context) {
    final colors = happyColors(context);
    final locale = Localizations.localeOf(context).toString();

    return Transform.rotate(
      angle: -0.026,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onOpenDay,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(6),
            boxShadow: [
              BoxShadow(
                color: colors.ink.withValues(alpha: 0.14),
                blurRadius: 22,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Stack(
              children: [
                const Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: _AirmailStripe(),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 18, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _PostcardHeader(
                        date: date,
                        relativeLabel: relativeLabel,
                        locale: locale,
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.only(top: 10),
                        decoration: BoxDecoration(
                          border: Border(
                            top: BorderSide(
                              color: colors.line,
                              style: BorderStyle.solid,
                            ),
                          ),
                        ),
                        child: Column(
                          children: notes
                              .map(
                                (note) => MemoryListItem(
                                  note: note,
                                  onTap: onOpenDay,
                                ),
                              )
                              .toList(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      _PostcardFooter(notes: notes),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PostcardHeader extends StatelessWidget {
  const _PostcardHeader({
    required this.date,
    required this.relativeLabel,
    required this.locale,
  });

  final DateTime date;
  final String relativeLabel;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final colors = happyColors(context);
    final dateText = DateFormat.yMMMd(locale).format(date);
    final postmarkDate =
        '${DateFormat('dd.MM', locale).format(date)}\n${date.year}';

    return SizedBox(
      height: 78,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      relativeLabel,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colors.accent,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      dateText,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                ),
              ),
              Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(
                  color: colors.accentSoft,
                  borderRadius: HappyTheme.compactRadius,
                  border: Border.all(color: colors.accent, width: 1.5),
                ),
                child: const Center(
                  child: Sparrow(pose: SparrowPose.happy, size: 52),
                ),
              ),
            ],
          ),
          Positioned(
            right: 58,
            top: 32,
            child: _Postmark(label: context.l10n.appTitle, date: postmarkDate),
          ),
        ],
      ),
    );
  }
}

class _Postmark extends StatelessWidget {
  const _Postmark({required this.label, required this.date});

  final String label;
  final String date;

  @override
  Widget build(BuildContext context) {
    final colors = happyColors(context);
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: colors.ink.withValues(alpha: 0.45)),
      ),
      transform: Matrix4.rotationZ(-0.2),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label.toUpperCase(),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.ink.withValues(alpha: 0.6),
              fontFamily: 'Space Mono',
              fontSize: 7,
              height: 1.05,
            ),
          ),
          Text(
            date,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.ink.withValues(alpha: 0.6),
              fontFamily: 'Space Mono',
              fontSize: 8,
              height: 1.05,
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

class _PostcardFooter extends StatelessWidget {
  const _PostcardFooter({required this.notes});

  final List<Note> notes;

  @override
  Widget build(BuildContext context) {
    final colors = happyColors(context);
    final dayNoteCount = notes.fold<int>(
      0,
      (count, note) => count + (note.dayNoteCount ?? 1),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            context.l10n.dayNoteCount(dayNoteCount),
            style: TextStyle(
              color: colors.muted,
              fontFamily: 'Space Mono',
              fontSize: 10,
            ),
          ),
        ),
        Flexible(
          child: Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              spacing: 6,
              children: notes.map((note) {
                return NoteNumberPill(
                  noteId: note.id,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                );
              }).toList(),
            ),
          ),
        ),
      ],
    );
  }
}
