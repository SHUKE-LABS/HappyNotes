import 'package:flutter/material.dart';
import 'package:happy_notes/utils/util.dart'; // Import Util
import 'package:happy_notes/theme/happy_colors.dart';
import 'package:happy_notes/theme/happy_theme.dart';
import 'package:happy_notes/widgets/happy_dialog.dart';

import '../../l10n/localizations.dart';

class PageSelector extends StatefulWidget {
  final int totalPages;
  final Function(int) onPageSelected;
  final VoidCallback onCancel;

  const PageSelector({
    Key? key,
    required this.totalPages,
    required this.onPageSelected,
    required this.onCancel,
  }) : super(key: key);

  @override
  PageSelectorState createState() => PageSelectorState();
}

class PageSelectorState extends State<PageSelector> {
  final TextEditingController _pageController = TextEditingController();
  final FocusNode _pageFocusNode = FocusNode();

  @override
  void dispose() {
    _pageController.dispose();
    _pageFocusNode.dispose();
    super.dispose();
  }

  void _submit() {
    final page = int.tryParse(_pageController.text);
    if (page != null && page > 0 && page <= widget.totalPages) {
      widget.onPageSelected(page);
    } else {
      Util.showError(
        ScaffoldMessenger.of(context),
        context.l10n.invalidPageNumber,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = happyColors(context);
    return HappyDialog(
      title: context.l10n.jumpToPage,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.l10n.pageRange(widget.totalPages),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pageController,
            focusNode: _pageFocusNode,
            autofocus: true,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.go,
            decoration: InputDecoration(
              border: OutlineInputBorder(
                borderRadius: HappyTheme.inputRadius,
                borderSide: BorderSide(color: colors.line),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: HappyTheme.inputRadius,
                borderSide: BorderSide(
                  color: colors.accent,
                  width: 2,
                ),
              ),
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: widget.onCancel,
          child: Text(context.l10n.cancel),
        ),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: _submit,
          style: FilledButton.styleFrom(
            backgroundColor: colors.accent,
            foregroundColor: colors.surface,
            shape: const RoundedRectangleBorder(
              borderRadius: HappyTheme.pillRadius,
            ),
          ),
          child: Text(context.l10n.go),
        ),
      ],
    );
  }
}
