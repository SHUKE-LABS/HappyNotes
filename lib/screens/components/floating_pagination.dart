import 'package:flutter/material.dart';
import 'page_selector.dart';
import '../../theme/happy_colors.dart';
import '../../theme/happy_theme.dart';
import '../../l10n/localizations.dart';
import '../../utils/popup_route_observer.dart';
import '../../widgets/popup_visibility.dart';

class FloatingPagination extends StatefulWidget {
  final int currentPage;
  final int totalPages;
  final Function(int) navigateToPage;
  final PopupRouteObserver? popupObserver;

  const FloatingPagination({
    Key? key,
    required this.currentPage,
    required this.totalPages,
    required this.navigateToPage,
    this.popupObserver,
  }) : super(key: key);

  @override
  FloatingPaginationState createState() => FloatingPaginationState();
}

class FloatingPaginationState extends State<FloatingPagination> {
  bool _pageSelectorOpen = false;

  void _handlePageSelected(BuildContext dialogContext, int page) {
    if (!_closePageSelector(dialogContext)) return;
    widget.navigateToPage(page);
  }

  void _handleCancel(BuildContext dialogContext) {
    _closePageSelector(dialogContext);
  }

  void _showPageSelector() {
    if (_pageSelectorOpen) return;
    _pageSelectorOpen = true;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => PageSelector(
        totalPages: widget.totalPages,
        onPageSelected: (page) => _handlePageSelected(dialogContext, page),
        onCancel: () => _handleCancel(dialogContext),
      ),
    ).whenComplete(() {
      _pageSelectorOpen = false;
    });
  }

  bool _closePageSelector(BuildContext dialogContext) {
    if (!_pageSelectorOpen) return false;
    final route = ModalRoute.of(dialogContext);
    if (route?.isCurrent != true) return false;

    _pageSelectorOpen = false;
    Navigator.of(dialogContext).pop();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned(
          right: 0,
          top: 100,
          child: PopupVisibility(
            observer: widget.popupObserver,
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
                              color: happyColors(context).ink,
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
