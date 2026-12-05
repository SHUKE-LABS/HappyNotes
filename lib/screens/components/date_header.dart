import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../theme/happy_colors.dart';

class DateHeader extends StatelessWidget {
  final DateTime date;
  final VoidCallback? onTap;
  final TextStyle? style;

  const DateHeader({
    super.key,
    required this.date,
    this.onTap,
    this.style,
  });

  @override
  Widget build(BuildContext context) {
    final colors = happyColors(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: InkWell(
        onTap: onTap,
        mouseCursor:
            onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
        child: Center(
          child: Text(
            _formatDate(context, date),
            style: style ??
                Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: colors.ink,
                    ),
          ),
        ),
      ),
    );
  }

  String _formatDate(BuildContext context, DateTime date) {
    final locale = Localizations.localeOf(context).toString();
    return '- ${DateFormat('EEEE, MMM d, yyyy', locale).format(date)} -';
  }
}
