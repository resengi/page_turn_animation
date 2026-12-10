import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:page_turn_animation/page_turn_animation.dart';
import 'package:page_turn_animation/src/page_turn_painter.dart';

import 'colors.dart';
import 'drawing_support.dart';

void main() {
  group('PageTurnAnimation', () {
    late ui.Image testImage;

    setUpAll(() async {
      testImage = await plainImage(Colors.blue);
    });

    tearDownAll(() {
      testImage.dispose();
    });

    /// The painter the last [PageTurnAnimation] pumped paints with.
    PageTurnPainter painterOf(WidgetTester tester) =>
        tester
                .widget<CustomPaint>(
                  find.descendant(
                    of: find.byType(PageTurnAnimation),
                    matching: find.byType(CustomPaint),
                  ),
                )
                .painter!
            as PageTurnPainter;

    testWidgets('paints its image at its animation\'s value, following the '
        'value as it is set and as the animation runs', (tester) async {
      final controller = AnimationController(
        vsync: const TestVSync(),
        duration: const Duration(milliseconds: 300),
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        PageTurnAnimation(
          image: testImage,
          animation: controller,
          direction: PageTurnDirection.forward,
        ),
      );
      expect(painterOf(tester).image, same(testImage));
      expect(painterOf(tester).progress, 0);

      controller.value = 0.5;
      await tester.pump();
      expect(painterOf(tester).progress, 0.5);

      controller.forward();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 75));
      expect(painterOf(tester).progress, closeTo(0.75, 1e-9));

      await tester.pump(const Duration(milliseconds: 100));
      expect(painterOf(tester).progress, 1);
    });

    testWidgets('paints by default the standard turn over the top edge, in '
        'the default style', (tester) async {
      await tester.pumpWidget(
        PageTurnAnimation(
          image: testImage,
          animation: const AlwaysStoppedAnimation(0.5),
          direction: PageTurnDirection.forward,
        ),
      );

      final painter = painterOf(tester);
      expect(painter.edge, PageTurnEdge.top);
      expect(painter.style, const PageTurnStyle());
      expect(painter.completionAngle, 360);
      expect(painter.fingerStart, 0);
      expect(painter.fingerAcross, 0.5);
      expect(painter.leanAngle, 0);
    });

    testWidgets('passes its edge and direction to its painter, in every '
        'combination', (tester) async {
      for (final edge in PageTurnEdge.values) {
        for (final direction in PageTurnDirection.values) {
          await tester.pumpWidget(
            PageTurnAnimation(
              image: testImage,
              animation: const AlwaysStoppedAnimation(0.5),
              direction: direction,
              edge: edge,
            ),
          );

          final painter = painterOf(tester);
          expect(painter.edge, edge, reason: '$edge $direction');
          expect(painter.direction, direction, reason: '$edge $direction');
        }
      }
    });

    testWidgets('as an unpositioned child of a stack, draws over the whole '
        'stack', (tester) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            children: [
              const Positioned.fill(child: ColoredBox(color: Colors.white)),
              PageTurnAnimation(
                image: testImage,
                animation: const AlwaysStoppedAnimation(0.5),
                direction: PageTurnDirection.forward,
              ),
            ],
          ),
        ),
      );

      expect(
        tester.getSize(
          find.descendant(
            of: find.byType(PageTurnAnimation),
            matching: find.byType(CustomPaint),
          ),
        ),
        tester.getSize(find.byType(Stack)),
      );
    });

    testWidgets('passes its style to its painter', (tester) async {
      const customStyle = PageTurnStyle(
        backgroundColor: Colors.red,
        shadowOpacity: 0.5,
        segments: 50,
      );

      await tester.pumpWidget(
        PageTurnAnimation(
          image: testImage,
          animation: const AlwaysStoppedAnimation(0.5),
          direction: PageTurnDirection.forward,
          style: customStyle,
        ),
      );

      expect(painterOf(tester).style, same(customStyle));
    });

    testWidgets('gives its painter the heights its style\'s shadow is blurred '
        'at and the paints it is drawn with, got once for its blur radius and '
        'shadow colour: the same for the frames it builds, for another of it, '
        'as for the next turn, and for a style that differs in neither, and '
        'new for one that does', (tester) async {
      final controller = AnimationController(vsync: const TestVSync());
      addTearDown(controller.dispose);
      Widget animation(PageTurnStyle style) => PageTurnAnimation(
        key: UniqueKey(),
        image: testImage,
        animation: controller,
        direction: PageTurnDirection.forward,
        style: style,
      );
      await tester.pumpWidget(animation(const PageTurnStyle()));
      final blurs = painterOf(tester).shadowBlurs;
      expect(blurs.isFor(const PageTurnStyle()), isTrue);

      controller.value = 0.5;
      await tester.pump();
      expect(painterOf(tester).progress, 0.5);
      expect(painterOf(tester).shadowBlurs, same(blurs));

      for (final alike in const [
        PageTurnStyle(),
        PageTurnStyle(shadowOpacity: 0.4, backgroundColor: Colors.amber),
        PageTurnStyle(shadowOpacity: 0),
      ]) {
        await tester.pumpWidget(animation(alike));
        expect(painterOf(tester).shadowBlurs, same(blurs), reason: '$alike');
      }

      await tester.pumpWidget(
        animation(const PageTurnStyle(shadowBlurRadius: 0)),
      );
      final sharp = painterOf(tester).shadowBlurs;
      expect(sharp, isNot(same(blurs)));
      expect(sharp.isFor(const PageTurnStyle(shadowBlurRadius: 0)), isTrue);
      expect(sharp.heights, [0]);
    });

    testWidgets('passes completionAngle and fingerStart to its painter', (
      tester,
    ) async {
      await tester.pumpWidget(
        PageTurnAnimation(
          image: testImage,
          animation: const AlwaysStoppedAnimation(0.5),
          direction: PageTurnDirection.forward,
          completionAngle: 225,
          fingerStart: 0.4,
        ),
      );

      final painter = painterOf(tester);
      expect(painter.completionAngle, 225);
      expect(painter.fingerStart, 0.4);
    });

    testWidgets('passes its back image to its painter, and has none unless '
        'given one', (tester) async {
      Future<PageTurnPainter> painterFor(ui.Image? backImage) async {
        await tester.pumpWidget(
          PageTurnAnimation(
            image: testImage,
            backImage: backImage,
            animation: const AlwaysStoppedAnimation(0.5),
            direction: PageTurnDirection.forward,
          ),
        );
        return painterOf(tester);
      }

      expect((await painterFor(testImage)).backImage, same(testImage));
      expect((await painterFor(null)).backImage, isNull);
    });

    testWidgets('passes its finger start, finger across and lean angle to its '
        'painter', (tester) async {
      await tester.pumpWidget(
        PageTurnAnimation(
          image: testImage,
          animation: const AlwaysStoppedAnimation(0.5),
          direction: PageTurnDirection.forward,
          fingerStart: 0.3,
          fingerAcross: 0.2,
          leanAngle: -40,
        ),
      );

      final painter = painterOf(tester);
      expect(painter.fingerStart, 0.3);
      expect(painter.fingerAcross, 0.2);
      expect(painter.leanAngle, -40);
    });

    testWidgets('accepts completion angles, finger starts, finger acrosses '
        'and lean angles over the whole of the ranges PageTurnInputs gives, '
        'the bounds included', (tester) async {
      for (final (completionAngle, fingerStart, fingerAcross, leanAngle)
          in const [
            (
              PageTurnInputs.minCompletionAngle,
              PageTurnInputs.minFingerStart,
              PageTurnInputs.minFingerAcross,
              PageTurnInputs.minLeanAngle,
            ),
            (
              PageTurnInputs.minCompletionAngle,
              PageTurnInputs.maxFingerStart,
              PageTurnInputs.maxFingerAcross,
              PageTurnInputs.maxLeanAngle,
            ),
            (
              PageTurnInputs.maxCompletionAngle,
              PageTurnInputs.minFingerStart,
              PageTurnInputs.maxFingerAcross,
              PageTurnInputs.minLeanAngle,
            ),
            (
              PageTurnInputs.maxCompletionAngle,
              PageTurnInputs.maxFingerStart,
              PageTurnInputs.minFingerAcross,
              PageTurnInputs.maxLeanAngle,
            ),
            (
              PageTurnInputs.maxCompletionAngle,
              PageTurnInputs.minFingerStart,
              PageTurnInputs.minFingerAcross,
              PageTurnInputs.standardLeanAngle,
            ),
          ]) {
        await tester.pumpWidget(
          PageTurnAnimation(
            image: testImage,
            animation: const AlwaysStoppedAnimation(0.5),
            direction: PageTurnDirection.forward,
            completionAngle: completionAngle,
            fingerStart: fingerStart,
            fingerAcross: fingerAcross,
            leanAngle: leanAngle,
          ),
        );
        expect(
          tester.takeException(),
          isNull,
          reason: '$completionAngle, $fingerStart, $fingerAcross, $leanAngle',
        );
      }
    });

    testWidgets('reports an ArgumentError naming completionAngle, '
        'fingerStart, fingerAcross or leanAngle when it is out of range or not '
        'finite, at any lean angle', (tester) async {
      const cases = [
        (
          completionAngle: 179.0,
          fingerStart: 0.0,
          fingerAcross: 0.5,
          leanAngle: 0.0,
          name: 'completionAngle',
        ),
        (
          completionAngle: 360.0001,
          fingerStart: 0.0,
          fingerAcross: 0.5,
          leanAngle: 0.0,
          name: 'completionAngle',
        ),
        (
          completionAngle: double.nan,
          fingerStart: 0.0,
          fingerAcross: 0.5,
          leanAngle: 30.0,
          name: 'completionAngle',
        ),
        (
          completionAngle: 360.0,
          fingerStart: -0.001,
          fingerAcross: 0.5,
          leanAngle: 0.0,
          name: 'fingerStart',
        ),
        (
          completionAngle: 360.0,
          fingerStart: 0.95,
          fingerAcross: 0.5,
          leanAngle: 0.0,
          name: 'fingerStart',
        ),
        (
          completionAngle: 360.0,
          fingerStart: double.infinity,
          fingerAcross: 0.5,
          leanAngle: -30.0,
          name: 'fingerStart',
        ),
        (
          completionAngle: 360.0,
          fingerStart: 0.0,
          fingerAcross: -0.001,
          leanAngle: 0.0,
          name: 'fingerAcross',
        ),
        (
          completionAngle: 360.0,
          fingerStart: 0.0,
          fingerAcross: 1.001,
          leanAngle: 30.0,
          name: 'fingerAcross',
        ),
        (
          completionAngle: 360.0,
          fingerStart: 0.0,
          fingerAcross: 0.5,
          leanAngle: 90.5,
          name: 'leanAngle',
        ),
        (
          completionAngle: 360.0,
          fingerStart: 0.0,
          fingerAcross: 0.5,
          leanAngle: double.nan,
          name: 'leanAngle',
        ),
      ];
      for (final c in cases) {
        await tester.pumpWidget(
          PageTurnAnimation(
            image: testImage,
            animation: const AlwaysStoppedAnimation(0.5),
            direction: PageTurnDirection.forward,
            completionAngle: c.completionAngle,
            fingerStart: c.fingerStart,
            fingerAcross: c.fingerAcross,
            leanAngle: c.leanAngle,
          ),
        );

        expect(
          tester.takeException(),
          isA<ArgumentError>().having((e) => e.name, 'name', c.name),
          reason: '$c',
        );
      }
    });
  });
}
