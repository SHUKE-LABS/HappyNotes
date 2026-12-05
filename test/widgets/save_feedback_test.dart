import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:happy_notes/theme/happy_colors.dart';
import 'package:happy_notes/theme/happy_theme.dart';
import 'package:happy_notes/utils/util.dart';
import 'package:happy_notes/widgets/sparrow.dart';

void main() {
  testWidgets('save success uses the chirping sparrow peek', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: HappyTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => Util.showSaveSuccess(
                ScaffoldMessenger.of(context),
                'Saved',
                colors: happyColors(context),
              ),
              child: const Text('Trigger'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Trigger'));
    await tester.pump();

    final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(snackBar.backgroundColor, HappyColors.light.accentSoft);
    expect(snackBar.shape, isA<RoundedRectangleBorder>());
    expect(find.text('Saved'), findsOneWidget);
    expect(
      tester.widget<Sparrow>(find.byType(Sparrow)).pose,
      SparrowPose.chirping,
    );
  });
}
