import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/clipboard_service.dart';

/// The system-drawn iOS paste button (`UIPasteControl`, iOS 16+).
///
/// iOS treats a tap on it as consent and hands over the clipboard without
/// asking. Show it only if [ClipboardService.hasSystemPasteControl] is true.
class IosPasteButton extends StatefulWidget {
  final Color foregroundColor;
  final Color backgroundColor;
  final ValueChanged<ClipboardContent> onPaste;

  /// Called with the measured state if iOS does not draw the button, which
  /// leaves it blank and dead.
  final ValueChanged<String> onNotDrawn;

  const IosPasteButton({
    super.key,
    required this.foregroundColor,
    required this.backgroundColor,
    required this.onPaste,
    required this.onNotDrawn,
  });

  @override
  State<IosPasteButton> createState() => _IosPasteButtonState();
}

class _IosPasteButtonState extends State<IosPasteButton> {
  /// The control asks for 41.3 x 34.3 points with bold text. Phones have shown
  /// it blank and dead below that; the simulator accepts 34 wide and does not
  /// show the problem.
  static const double _width = 44;

  MethodChannel? _channel;

  void _onPlatformViewCreated(int id) {
    _channel?.setMethodCallHandler(null);
    _channel = MethodChannel('${ClipboardService.pasteControlId}_$id')
      ..setMethodCallHandler(_handleCall);
  }

  Future<void> _handleCall(MethodCall call) async {
    if (!mounted) return;
    switch (call.method) {
      case 'paste':
        widget.onPaste(ClipboardService.contentFromPasteControl(
            call.arguments as Map<Object?, Object?>));
      case 'notDrawn':
        widget.onNotDrawn(call.arguments as String);
    }
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final foreground = widget.foregroundColor.toARGB32();
    final background = widget.backgroundColor.toARGB32();
    return SizedBox(
      width: _width,
      child: UiKitView(
        // Colours are fixed at creation, so a theme change needs a new view.
        key: ValueKey<(int, int)>((foreground, background)),
        viewType: ClipboardService.pasteControlId,
        creationParams: <String, int>{
          'foreground': foreground,
          'background': background,
        },
        creationParamsCodec: const StandardMessageCodec(),
        onPlatformViewCreated: _onPlatformViewCreated,
      ),
    );
  }
}
