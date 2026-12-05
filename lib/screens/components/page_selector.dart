import 'package:flutter/material.dart';
import 'package:happy_notes/utils/util.dart'; // Import Util
import 'package:happy_notes/theme/happy_colors.dart';
import 'package:happy_notes/theme/happy_theme.dart';

import '../../app_config.dart';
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
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!AppConfig.isIOSWeb) {
        FocusScope.of(context).requestFocus(_pageFocusNode);
      }
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    _pageFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = happyColors(context);
    return Dialog(
      backgroundColor: colors.surface,
      surfaceTintColor: colors.surface,
      elevation: 8,
      shape: const RoundedRectangleBorder(
        borderRadius: HappyTheme.dialogRadius,
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: 300,
          maxHeight: 200,
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _pageController,
                focusNode: _pageFocusNode,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: context.l10n.enterPageNumber(widget.totalPages),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: HappyTheme.inputRadius,
                    borderSide: BorderSide(
                      color: colors.accent,
                      width: 2,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  onPressed: () {
                    final page = int.tryParse(_pageController.text);
                    if (page != null && page > 0 && page <= widget.totalPages) {
                      widget.onPageSelected(page);
                    } else {
                      Util.showError(
                        ScaffoldMessenger.of(context),
                        context.l10n.invalidPageNumber,
                      );
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: colors.accent,
                    foregroundColor: colors.surface,
                    elevation: 1,
                    shadowColor: colors.ink.withValues(alpha: 0.1),
                    shape: const RoundedRectangleBorder(
                      borderRadius: HappyTheme.pillRadius,
                    ),
                  ),
                  child: Text(context.l10n.ok),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
