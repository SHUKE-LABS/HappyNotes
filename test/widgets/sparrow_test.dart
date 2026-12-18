import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:happy_notes/theme/happy_colors.dart';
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
    expect(find.byType(DecoratedBox), findsNothing);
    for (final element in find.byType(SvgPicture).evaluate()) {
      expect(
          tester.widget<SvgPicture>(find.byElementPredicate((candidate) {
            return candidate == element;
          })).excludeFromSemantics,
          isTrue);
    }

    final loader = tester
        .widget<SvgPicture>(find.byType(SvgPicture).first)
        .bytesLoader as SvgAssetLoader;
    expect(
      loader.colorMapper!.substitute(
        null,
        'path',
        'fill',
        const Color(0xFFFFFFFF),
      ),
      HappyColors.light.surface,
    );
    expect(
      loader.colorMapper!.substitute(
        null,
        'path',
        'fill',
        const Color(0xFFFF7A45),
      ),
      HappyColors.light.accent,
    );
  });

  testWidgets('uses the light sparrow treatment on dark backgrounds',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: HappyTheme.light(),
        darkTheme: HappyTheme.dark(),
        themeMode: ThemeMode.dark,
        home: const Sparrow(size: 96),
      ),
    );
    await tester.pumpAndSettle();

    final picture = tester.widget<SvgPicture>(find.byType(SvgPicture));
    final loader = picture.bytesLoader as SvgAssetLoader;
    expect(loader.theme?.currentColor, const Color(0xFF2A2D3A));
    expect(
      loader.colorMapper!.substitute(
        null,
        'path',
        'fill',
        const Color(0xFFFFFFFF),
      ),
      const Color(0xFFF4F1EA),
    );
    expect(
      loader.colorMapper!.substitute(
        null,
        'path',
        'fill',
        const Color(0xFFFF7A45),
      ),
      HappyColors.dark.accent,
    );

    final decorationFinder = find.ancestor(
      of: find.byType(SvgPicture),
      matching: find.byType(DecoratedBox),
    );
    expect(decorationFinder, findsOneWidget);
    final decoration = tester.widget<DecoratedBox>(decorationFinder);
    final boxDecoration = decoration.decoration as BoxDecoration;
    expect(boxDecoration.shape, BoxShape.circle);
    expect(boxDecoration.color, const Color(0xFFF4F1EA));
  });
}
