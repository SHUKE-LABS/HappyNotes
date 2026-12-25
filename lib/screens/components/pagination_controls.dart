import 'package:flutter/material.dart';
import 'package:happy_notes/utils/util.dart'; // Import Util
import 'package:happy_notes/l10n/localizations.dart';
import 'package:happy_notes/theme/happy_colors.dart';
import 'package:happy_notes/theme/happy_theme.dart';

class PaginationControls extends StatefulWidget {
  /// The buttons and the space around them. An add button that floats over the
  /// page moves up by this much, so that it does not cover them.
  static const double height = _buttonHeight + 2 * _padding;
  static const double _buttonHeight = 42;
  static const double _padding = 8;

  final int currentPage;
  final int totalPages;
  final Function(int) navigateToPage;

  const PaginationControls({
    Key? key,
    required this.currentPage,
    required this.totalPages,
    required this.navigateToPage,
  }) : super(key: key);

  @override
  PaginationControlsState createState() => PaginationControlsState();
}

class PaginationControlsState extends State<PaginationControls> {
  final TextEditingController _pageController = TextEditingController();
  bool showPageSelector = false;

  @override
  void initState() {
    super.initState();
    _pageController.text = widget.currentPage.toString();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _handlePageChange() {
    final int? newPage = int.tryParse(_pageController.text);
    if (newPage != null && newPage > 0 && newPage <= widget.totalPages) {
      widget.navigateToPage(newPage);
      _hidePageSelector();
    } else {
      Util.showError(
          ScaffoldMessenger.of(context), context.l10n.invalidPageNumber);
    }
  }

  void _showPageSelector() {
    setState(() {
      showPageSelector = true;
      _pageController.text = widget.currentPage.toString();
    });
  }

  void _hidePageSelector() {
    if (!showPageSelector) return;
    setState(() {
      showPageSelector = false;
    });
  }

  Widget _buildButton(String text, VoidCallback? onPressed) {
    final colors = happyColors(context);
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: text,
      child: GestureDetector(
        onLongPress: _showPageSelector,
        child: SizedBox(
          width: 120,
          height: PaginationControls._buttonHeight,
          child: ElevatedButton(
            onPressed: onPressed,
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.surface,
              foregroundColor: colors.accent,
              disabledBackgroundColor: colors.disabledBackground,
              disabledForegroundColor: colors.disabled,
              elevation: 1,
              shadowColor: colors.ink.withValues(alpha: 0.1),
              side: BorderSide(color: colors.accent),
              shape: const RoundedRectangleBorder(
                borderRadius: HappyTheme.pillRadius,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
            child: Text(text),
          ),
        ),
      ),
    );
  }

  Widget _buildPageIndicator(BuildContext context) {
    final colors = happyColors(context);
    final label = context.l10n.pageOf(
      widget.currentPage,
      widget.totalPages,
    );

    return Semantics(
      label: label,
      child: GestureDetector(
        onLongPress: _showPageSelector,
        child: Material(
          color: colors.accent,
          elevation: 1,
          shadowColor: colors.ink.withValues(alpha: 0.1),
          shape: const RoundedRectangleBorder(
            borderRadius: HappyTheme.pillRadius,
          ),
          child: InkWell(
            onTap: null,
            borderRadius: HappyTheme.pillRadius,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: colors.surface,
                    ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = happyColors(context);
    return Stack(
      children: [
        // This transparent container ensures the GestureDetector covers the whole area
        Positioned.fill(
          child: GestureDetector(
            onTap: _hidePageSelector,
            behavior: HitTestBehavior.opaque,
            child: Container(
              color: Colors.transparent,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(PaginationControls._padding),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildButton(
                  context.l10n.previous,
                  widget.currentPage > 1
                      ? () {
                          widget.navigateToPage(widget.currentPage - 1);
                        }
                      : null),
              const SizedBox(width: 20),
              if (!showPageSelector)
                _buildPageIndicator(context)
              else
                GestureDetector(
                  onTap: () {
                    /* Prevent taps from bubbling up */
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 64,
                        child: TextField(
                          controller: _pageController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            border: const OutlineInputBorder(
                              borderRadius: HappyTheme.inputRadius,
                              borderSide: BorderSide(),
                            ),
                            enabledBorder: OutlineInputBorder(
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
                          onSubmitted: (_) => _handlePageChange(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: _handlePageChange,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: colors.accent,
                          foregroundColor: colors.surface,
                          elevation: 1,
                          shadowColor: colors.ink.withValues(alpha: 0.1),
                          shape: const RoundedRectangleBorder(
                            borderRadius: HappyTheme.pillRadius,
                          ),
                        ),
                        child: Text(context.l10n.go),
                      ),
                    ],
                  ),
                ),
              const SizedBox(width: 20),
              _buildButton(
                  context.l10n.next,
                  widget.currentPage < widget.totalPages
                      ? () {
                          widget.navigateToPage(widget.currentPage + 1);
                        }
                      : null),
            ],
          ),
        ),
      ],
    );
  }
}
