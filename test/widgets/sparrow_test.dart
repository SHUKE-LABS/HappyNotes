import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:happy_notes/theme/happy_theme.dart';
import 'package:happy_notes/widgets/sparrow.dart';

void main() {
  testWidgets('renders every pose and excludes the artwork from semantics',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: HappyTheme.light(),
        home: const Row(
          children: [
            Sparrow(pose: SparrowPose.idle),
            Sparrow(pose: SparrowPose.chirping),
            Sparrow(pose: SparrowPose.happy),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SvgPicture), findsNWidgets(3));
    expect(find.byType(ExcludeSemantics), findsAtLeastNWidgets(3));
    for (final element in find.byType(SvgPicture).evaluate()) {
      expect(
          tester.widget<SvgPicture>(find.byElementPredicate((candidate) {
            return candidate == element;
          })).excludeFromSemantics,
          isTrue);
    }
  });
}
