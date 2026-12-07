import 'package:flutter/material.dart';
import 'page_selector.dart';
import '../../theme/happy_colors.dart';
import '../../theme/happy_theme.dart';
import '../../l10n/localizations.dart';

class FloatingPagination extends StatefulWidget {
  final int currentPage;
  final int totalPages;
  final Function(int) navigateToPage;

  const FloatingPagination({
    Key? key,
    required this.currentPage,
    required this.totalPages,
    required this.navigateToPage,
  }) : super(key: key);

  @override
  FloatingPaginationState createState() => FloatingPaginationState();
}

class FloatingPaginationState extends State<FloatingPagination> {
  bool showPageSelector = false;

  void _handlePageSelected(int page) {
    setState(() {
      showPageSelector = false;
    });
    widget.navigateToPage(page);
  }

  void _handleCancel() {
    setState(() {
      showPageSelector = false;
    });
  }

  void _showPageSelector() {
    setState(() {
      showPageSelector = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = happyColors(context);
    return Stack(
      children: [
        if (showPageSelector)
          GestureDetector(
            onTap: _handleCancel,
            behavior: HitTestBehavior.opaque,
            child: Container(
              color: colors.ink.withValues(alpha: 0.28),
              child: Center(
                child: Material(
                  color: Colors.transparent,
                  child: PageSelector(
                    totalPages: widget.totalPages,
                    onPageSelected: _handlePageSelected,
                    onCancel: _handleCancel,
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          right: 0,
          top: 100,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Hero(
                  tag: 'prevPage',
                  child: _buildPageButton(
                    label: context.l10n.previous,
                    enabled: widget.currentPage > 1,
                    onPressed: widget.currentPage == 1
                        ? null
                        : () => widget.navigateToPage(widget.currentPage - 1),
                    child: const Icon(Icons.arrow_upward),
                  ),
                ),
                const SizedBox(height: 8),
                Hero(
                  tag: 'currPage',
                  child: _buildPageButton(
                    label: context.l10n.pageOf(
                      widget.currentPage,
                      widget.totalPages,
                    ),
                    enabled: false,
                    onPressed: null,
                    current: true,
                    child: Text(
                      '${widget.currentPage}',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            color: colors.ink,
                          ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Hero(
                  tag: 'nextPage',
                  child: _buildPageButton(
                    label: context.l10n.next,
                    enabled: widget.currentPage < widget.totalPages,
                    onPressed: widget.currentPage == widget.totalPages
                        ? null
                        : () => widget.navigateToPage(widget.currentPage + 1),
                    child: const Icon(Icons.arrow_downward),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPageButton({
    required String label,
    required bool enabled,
    required VoidCallback? onPressed,
    required Widget child,
    bool current = false,
  }) {
    final colors = happyColors(context);
    final foregroundColor = enabled ? colors.accent : colors.disabled;

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: GestureDetector(
        // iOS Safari treats the touch release as the user gesture. Opening
        // here lets autofocus request the keyboard; if WebKit rejects that,
        // the focused field still provides the tap-to-focus fallback.
        onLongPressUp: _showPageSelector,
        child: Opacity(
          opacity: 0.5,
          child: Material(
            color: current
                ? colors.accentSoft
                : enabled
                    ? colors.surface
                    : colors.disabledBackground,
            elevation: 2,
            shadowColor: colors.ink.withValues(alpha: 0.12),
            shape: RoundedRectangleBorder(
              borderRadius: HappyTheme.pillRadius,
              side: BorderSide(
                color: current ? colors.accent : colors.line,
              ),
            ),
            child: InkWell(
              onTap: onPressed,
              borderRadius: HappyTheme.pillRadius,
              child: SizedBox(
                width: 52,
                height: 36,
                child: IconTheme(
                  data: IconThemeData(color: foregroundColor, size: 20),
                  child: Center(child: child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
