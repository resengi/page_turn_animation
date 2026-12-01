import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart'
    show DeviceGestureSettings, PointerDeviceKind;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:page_turn_animation/page_turn_animation.dart';
import 'package:page_turn_animation/src/view/page_turn_drag.dart';

import 'page_turn_view_harness.dart';

void main() {
  useViewHarness();

  group('a drag toward the hinge', () {
    // Accepted 700 from the hinge, the drag holds the paper there, which
    // comes to the hinge in 700: at the standard progress threshold of 0.3 a
    // page let go turns on once the finger has come 210 from there.

    testWidgets('turns on when let go past the progress threshold', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));

      await pullAndLetGo(tester, nearTheRight, const Offset(-215, 0));

      expect(page(1), findsOneWidget);
      expect(page(0), findsNothing);
      expect(controller.page, 1);
      expect(changed, [1]);
    });

    testWidgets('falls back when let go short of the progress threshold', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));
      final before = tester.state(find.byType(TestPage));

      await pullAndLetGo(tester, nearTheRight, const Offset(-190, 0));

      expect(page(0), findsOneWidget);
      expect(page(1), findsNothing);
      expect(controller.page, 0);
      expect(changed, isEmpty);
      expect(tester.state(find.byType(TestPage)), same(before));
    });

    testWidgets('a page let go falls back by the view\'s curve', (
      tester,
    ) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: view(
            duration: const Duration(seconds: 4),
            // Keeps the page where it is let go for the first half of its
            // way back, which takes its share of the four seconds.
            curve: const Threshold(0.5),
            itemBuilder: marked,
          ),
        ),
      );

      final (gesture, time) = await pull(
        tester,
        nearTheRight,
        const Offset(-150, 0),
      );
      final held = await pixelsOf(tester, key);
      await gesture.up(timeStamp: time + atRest);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(await pixelsOf(tester, key), equals(held));
      await tester.pumpAndSettle();
      expect(changed, isEmpty);
    });

    testWidgets('the progress threshold is the drag\'s setting', (
      tester,
    ) async {
      await tester.pumpWidget(
        view(drag: const PageTurnDrag(dragProgressThreshold: 0.5)),
      );

      // At 0.5 the finger has to come 350 from where the drag is accepted.
      await pullAndLetGo(tester, nearTheRight, const Offset(-340, 0));
      expect(page(0), findsOneWidget);

      await pullAndLetGo(tester, nearTheRight, const Offset(-360, 0));
      expect(page(1), findsOneWidget);
      expect(changed, [1]);
    });

    testWidgets('a page stays held, and the page shown the same, while the '
        'finger holds it', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));

      final (gesture, time) = await pull(
        tester,
        nearTheRight,
        const Offset(-300, 0),
      );

      // Held part-way: both pages are there, and the page has not changed.
      expect(page(0), findsOneWidget);
      expect(page(1), findsOneWidget);
      expect(controller.page, 0);
      await tester.pump(const Duration(seconds: 2));
      expect(page(1), findsOneWidget);
      expect(changed, isEmpty);

      await gesture.up(timeStamp: time + atRest);
      await tester.pumpAndSettle();
      expect(controller.page, 1);
    });

    testWidgets('a pull at a slant counts by its length', (tester) async {
      await tester.pumpWidget(view());

      // Held 700 from the hinge, a page turns on at a pull of 210: 140
      // toward the hinge and 140 along it is a pull of 198, and 150 each way
      // one of 212.
      await pullAndLetGo(tester, nearTheRight, const Offset(-140, -140));
      expect(page(0), findsOneWidget);
      expect(changed, isEmpty);

      await pullAndLetGo(tester, nearTheRight, const Offset(-150, -150));
      expect(page(1), findsOneWidget);
      expect(changed, [1]);
    });

    for (final (name, at, by) in [
      ('straight', nearTheRight, const Offset(-300, 0)),
      ('at a slant up the page', nearTheRight, const Offset(-200, -200)),
      ('at a slant down the page', nearTheRight, const Offset(-200, 200)),
      ('from high on the page', const Offset(700, 120), const Offset(-250, 60)),
    ]) {
      testWidgets('a page pulled $name is drawn as the engine draws its '
          'drag\'s turn', (tester) async {
        final held = await heldPixels(
          tester,
          view(itemBuilder: marked),
          at,
          by,
        );

        final (drag, turn) = dragged(at, by);
        final engine = await engineFrame(
          tester,
          flat: markedPage(1),
          face: markedPage(0),
          progress: turn.progress,
          fingerStart: drag.fingerStart,
          fingerAcross: drag.fingerAcross,
          leanAngle: turn.leanAngle,
        );
        expect(held, equals(engine));
      });
    }

    testWidgets('a page is dragged, and drawn, by the view\'s style', (
      tester,
    ) async {
      const style = PageTurnStyle(curlIntensity: 2.5, shadowOpacity: 0.2);
      const by = Offset(-300, 80);
      final held = await heldPixels(
        tester,
        view(style: style, itemBuilder: marked),
        nearTheRight,
        by,
      );

      final (drag, turn) = dragged(nearTheRight, by, style: style);
      final engine = await engineFrame(
        tester,
        flat: markedPage(1),
        face: markedPage(0),
        progress: turn.progress,
        fingerStart: drag.fingerStart,
        fingerAcross: drag.fingerAcross,
        leanAngle: turn.leanAngle,
        style: style,
      );
      expect(held, equals(engine));
      // The style sets how far the same pull turns the page.
      expect(turn.progress, isNot(dragged(nearTheRight, by).$2.progress));
    });

    testWidgets('that holds the paper takes no drag curve', (tester) async {
      Future<Uint8List> heldWith(Curve curve) => heldPixels(
        tester,
        view(
          drag: PageTurnDrag(dragCurve: curve),
          itemBuilder: marked,
        ),
        nearTheRight,
        const Offset(-300, 0),
      );

      expect(
        await heldWith(Curves.decelerate),
        equals(await heldWith(Curves.linear)),
      );
    });

    testWidgets('a pull along the hinge turns the page', (tester) async {
      await tester.pumpWidget(view());

      await pullAndLetGo(
        tester,
        const Offset(700, 100),
        const Offset(0, 250),
        claim: const Offset(0, 40),
      );

      expect(page(1), findsOneWidget);
      expect(changed, [1]);
    });

    testWidgets('a pull along the hinge turns nothing where the drag lets '
        'the page lean none', (tester) async {
      await tester.pumpWidget(view(drag: const PageTurnDrag(maxLeanAngle: 0)));

      await pullAndLetGo(
        tester,
        const Offset(700, 100),
        const Offset(0, 250),
        claim: const Offset(0, 40),
      );

      expect(tester.takeException(), isNull);
      expect(page(0), findsOneWidget);
      expect(changed, isEmpty);
    });

    testWidgets('a page lifted by a pull along the hinge stays lifted when '
        'the finger moves further from the hinge', (tester) async {
      final key = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(key: key, child: view()));
      final flat = await pixelsOf(tester, key);

      final (gesture, time) = await pull(
        tester,
        middle,
        const Offset(0, 200),
        claim: const Offset(0, 40),
      );
      await gesture.moveBy(const Offset(1, 0), timeStamp: time + slowly ~/ 10);
      await tester.pump();

      expect(await pixelsOf(tester, key), isNot(equals(flat)));

      await gesture.up(timeStamp: time + atRest);
      await tester.pumpAndSettle();
    });

    testWidgets('the turn starts from where the finger last started toward '
        'the hinge', (tester) async {
      await tester.pumpWidget(view());

      // Started toward the hinge 300 from it, the finger goes out to 700 from
      // it, the page lying flat, and comes 215 back.
      final (gesture, start) = await pull(
        tester,
        const Offset(300, 300),
        const Offset(-10, 0),
      );
      var time = start + atRest;
      await gesture.moveBy(const Offset(410, 0), timeStamp: time);
      for (var moved = 0; moved < 10; moved++) {
        time += slowly ~/ 10;
        await gesture.moveBy(const Offset(-21.5, 0), timeStamp: time);
      }
      await gesture.up(timeStamp: time + atRest);
      await tester.pumpAndSettle();

      expect(page(1), findsOneWidget);
      expect(changed, [1]);
    });

    // Accepted 30 from the hinge, the drag holds the nearest paper the page
    // turn can hold, 80 from it: at a progress threshold of 0.5 that paper
    // turns on once it has come 40.

    testWidgets('near the hinge, the paper moves twice as fast as the '
        'finger', (tester) async {
      await tester.pumpWidget(
        view(drag: const PageTurnDrag(dragProgressThreshold: 0.5)),
      );

      // The paper has come twice the finger's 18, then 22: 36, then 44.
      await pullAndLetGo(tester, const Offset(30, 300), const Offset(-18, 0));
      expect(page(0), findsOneWidget);

      await pullAndLetGo(tester, const Offset(30, 300), const Offset(-22, 0));
      expect(page(1), findsOneWidget);
      expect(changed, [1]);
    });

    testWidgets('near the hinge, the paper moves no faster than the drag\'s '
        'limit', (tester) async {
      // The finger comes 20, which moves the paper as many times over as
      // the limit lets it, up to 80 / 30 times, the most that brings it to
      // the hinge with the finger: 20, 40, then 53.3. At a progress threshold
      // of 0.6 it turns on once it has come 48.
      Future<void> pullWith(double limit) async {
        await tester.pumpWidget(
          view(
            drag: PageTurnDrag(dragProgressThreshold: 0.6, maxSpeedUp: limit),
          ),
        );
        await pullAndLetGo(tester, const Offset(30, 300), const Offset(-20, 0));
      }

      await pullWith(1);
      expect(page(0), findsOneWidget);

      await pullWith(2);
      expect(page(0), findsOneWidget);

      await pullWith(double.infinity);
      expect(page(1), findsOneWidget);
      expect(changed, [1]);
    });

    testWidgets('within the free-edge grip, the free edge is held and gains '
        'on the finger', (tester) async {
      // Gripped 100 short of the free edge, the finger comes 160. Holding the
      // paper under it, that is short of 0.3 of its 700 to the hinge, 210.
      // Holding the free edge, which gains on the finger from twice its
      // speed, it has come 160 + 100 × (1 − (1 − 160 / 200)²), 256: past 0.3
      // of its 800, 240.
      Future<void> pullWith(double freeEdgeGrip) async {
        await tester.pumpWidget(
          view(drag: PageTurnDrag(freeEdgeGrip: freeEdgeGrip)),
        );
        await pullAndLetGo(tester, nearTheRight, const Offset(-160, 0));
      }

      await pullWith(0);
      expect(page(0), findsOneWidget);

      await pullWith(0.2);
      expect(page(1), findsOneWidget);
      expect(changed, [1]);
    });
  });

  group('a drag away from the hinge', () {
    // The drag box is 0.7 of the page's 800, 560: at the standard progress
    // threshold of 0.3 a page let go turns back once the finger has come 168
    // through it from where the drag is accepted.

    late PageTurnController controller;

    setUp(() => controller = controllerOn(2));

    testWidgets('turns back when let go past the progress threshold', (
      tester,
    ) async {
      await tester.pumpWidget(view(controller: controller));

      await pullAndLetGo(tester, nearTheLeft, const Offset(175, 0));

      expect(page(1), findsOneWidget);
      expect(page(2), findsNothing);
      expect(controller.page, 1);
      expect(changed, [1]);
    });

    testWidgets('falls back when let go short of the progress threshold', (
      tester,
    ) async {
      await tester.pumpWidget(view(controller: controller));

      await pullAndLetGo(tester, nearTheLeft, const Offset(140, 0));

      expect(page(2), findsOneWidget);
      expect(page(1), findsNothing);
      expect(controller.page, 2);
      expect(changed, isEmpty);
    });

    testWidgets('the drag box is the drag\'s setting', (tester) async {
      // A box of 200, which turns the page back at 60.
      await tester.pumpWidget(
        view(
          controller: controller,
          drag: const PageTurnDrag(dragBoxFraction: 0.25),
        ),
      );

      await pullAndLetGo(tester, nearTheLeft, const Offset(70, 0));

      expect(page(1), findsOneWidget);
      expect(changed, [1]);
    });

    testWidgets('travel past the end of the drag box is left out', (
      tester,
    ) async {
      await tester.pumpWidget(
        view(
          controller: controller,
          drag: const PageTurnDrag(dragBoxFraction: 0.25),
        ),
      );

      // 500 through a box of 200, then 150 back: 50 into the box.
      final (gesture, time) = await pull(
        tester,
        nearTheLeft,
        const Offset(500, 0),
      );
      await gesture.moveBy(const Offset(-150, 0), timeStamp: time + atRest);
      await gesture.up(timeStamp: time + atRest * 2);
      await tester.pumpAndSettle();

      expect(page(2), findsOneWidget);
      expect(changed, isEmpty);
    });

    testWidgets('the drag curve sets how far the page is turned', (
      tester,
    ) async {
      // 280 past the drag's acceptance is half way through the box, 0.7 of
      // the page's 800: the page turns half way in step with the finger, and
      // three quarters of the way, ahead of it, by Curves.decelerate.
      for (final (curve, progress) in [
        (Curves.linear, 0.5),
        (Curves.decelerate, 0.75),
      ]) {
        final held = await heldPixels(
          tester,
          view(
            controller: controllerOn(2),
            drag: PageTurnDrag(dragCurve: curve),
            itemBuilder: marked,
          ),
          nearTheLeft,
          const Offset(280, 0),
        );

        final engine = await engineFrame(
          tester,
          flat: markedPage(2),
          face: markedPage(1),
          progress: progress,
          direction: PageTurnDirection.backward,
        );
        expect(held, equals(engine));
      }
    });

    testWidgets('the drag curve does not change when the page turns back', (
      tester,
    ) async {
      // The curve leaves the page flat through the first nine tenths of the
      // box.
      await tester.pumpWidget(
        view(
          controller: controller,
          drag: const PageTurnDrag(dragCurve: Threshold(0.9)),
        ),
      );

      await pullAndLetGo(tester, nearTheLeft, const Offset(175, 0));

      expect(page(1), findsOneWidget);
      expect(changed, [1]);
    });
  });

  group('a flick', () {
    testWidgets('toward the hinge turns the page on from a short drag', (
      tester,
    ) async {
      await tester.pumpWidget(view());

      await tester.flingFrom(nearTheRight, const Offset(-100, 0), 1000);
      await tester.pumpAndSettle();

      expect(page(1), findsOneWidget);
      expect(changed, [1]);
    });

    testWidgets('away from the hinge lets a long drag toward it fall back', (
      tester,
    ) async {
      await tester.pumpWidget(view());

      final (gesture, time) = await pull(
        tester,
        nearTheRight,
        const Offset(-500, 0),
      );
      await flick(tester, gesture, const Offset(20, 0), time);

      expect(page(0), findsOneWidget);
      expect(changed, isEmpty);
    });

    testWidgets('away from the hinge turns the page back from a short drag', (
      tester,
    ) async {
      final controller = controllerOn(2);
      await tester.pumpWidget(view(controller: controller));

      await tester.flingFrom(nearTheLeft, const Offset(100, 0), 1000);
      await tester.pumpAndSettle();

      expect(page(1), findsOneWidget);
      expect(changed, [1]);
    });

    testWidgets('toward the hinge lets a long drag away from it fall back', (
      tester,
    ) async {
      final controller = controllerOn(2);
      await tester.pumpWidget(view(controller: controller));

      final (gesture, time) = await pull(
        tester,
        nearTheLeft,
        const Offset(500, 0),
      );
      await flick(tester, gesture, const Offset(-20, 0), time);

      expect(page(2), findsOneWidget);
      expect(changed, isEmpty);
    });

    testWidgets('is faster than a tenth of the page\'s length a second, '
        'left to the view', (tester) async {
      await tester.pumpWidget(view());

      // On a page 800 long that is 80 a second. A mouse let go that slowly
      // has still moved a fling's least distance, which a finger has not.
      await tester.flingFrom(
        nearTheRight,
        const Offset(-100, 0),
        60,
        deviceKind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(page(0), findsOneWidget);

      await tester.flingFrom(
        nearTheRight,
        const Offset(-100, 0),
        100,
        deviceKind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(page(1), findsOneWidget);
      expect(changed, [1]);
    });

    testWidgets('is faster than the drag\'s flick speed', (tester) async {
      // 2 page lengths a second is 1600 a second.
      await tester.pumpWidget(view(drag: const PageTurnDrag(flickSpeed: 2)));

      await tester.flingFrom(nearTheRight, const Offset(-100, 0), 1000);
      await tester.pumpAndSettle();

      expect(page(0), findsOneWidget);
      expect(changed, isEmpty);
    });

    testWidgets('is as slow as the drag\'s flick speed allows', (tester) async {
      // 0.02 page lengths a second is 16 a second: a mouse let go at 30 a
      // second flicks the page. A finger that slow has not moved a fling's
      // least distance.
      await tester.pumpWidget(view(drag: const PageTurnDrag(flickSpeed: 0.02)));

      final gesture = await tester.startGesture(
        nearTheRight,
        kind: PointerDeviceKind.mouse,
      );
      var time = Duration.zero;
      for (var moved = 0; moved < 50; moved++) {
        time += const Duration(milliseconds: 20);
        await gesture.moveBy(const Offset(-0.6, 0), timeStamp: time);
      }
      await gesture.up(timeStamp: time);
      await tester.pumpAndSettle();

      expect(page(1), findsOneWidget);
      expect(changed, [1]);
    });

    testWidgets('is no slower than the flick speed on a short page', (
      tester,
    ) async {
      // On a page 300 long a flick is faster than 30 a second: a mouse let
      // go at 20 a second after a short drag leaves the page to fall back.
      await tester.pumpWidget(
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: 300, height: 300, child: view()),
        ),
      );

      final gesture = await tester.startGesture(
        const Offset(250, 150),
        kind: PointerDeviceKind.mouse,
      );
      var time = Duration.zero;
      for (var moved = 0; moved < 60; moved++) {
        time += const Duration(milliseconds: 20);
        await gesture.moveBy(const Offset(-0.4, 0), timeStamp: time);
      }
      await gesture.up(timeStamp: time);
      await tester.pumpAndSettle();

      expect(page(0), findsOneWidget);
      expect(changed, isEmpty);
    });

    testWidgets('is judged by the speed along the page alone', (tester) async {
      final controller = controllerOn(2);
      await tester.pumpWidget(view(controller: controller));

      // A short drag away from the hinge by a mouse, let go moving 600 a
      // second along the hinge and 50 a second away from it, under the 80 a
      // second of a flick: the page falls back.
      final gesture = await tester.startGesture(
        nearTheLeft,
        kind: PointerDeviceKind.mouse,
      );
      var time = Duration.zero;
      for (var moved = 0; moved < 3; moved++) {
        time += const Duration(milliseconds: 20);
        await gesture.moveBy(const Offset(10, 0), timeStamp: time);
      }
      for (var moved = 0; moved < 10; moved++) {
        time += const Duration(milliseconds: 20);
        await gesture.moveBy(const Offset(1, 12), timeStamp: time);
      }
      await gesture.up(timeStamp: time);
      await tester.pumpAndSettle();

      expect(page(2), findsOneWidget);
      expect(changed, isEmpty);
    });

    // A finger that slides 36 along the hinge as it lets go, 3 along the
    // page, has not moved a fling's least distance along the page, though it
    // moves along it faster than the standard flick speed: 100 a second
    // against 80.

    testWidgets('is no flick away where the finger slides along the hinge, '
        'drifting from it: a long drag turns on', (tester) async {
      await tester.pumpWidget(view());

      final (gesture, time) = await pull(
        tester,
        nearTheRight,
        const Offset(-500, 0),
      );
      await flick(tester, gesture, const Offset(1, 12), time);

      expect(page(1), findsOneWidget);
      expect(changed, [1]);
    });

    testWidgets('is no flick on where the finger slides along the hinge, '
        'drifting toward it: a short drag falls back', (tester) async {
      await tester.pumpWidget(view());

      final (gesture, time) = await pull(
        tester,
        nearTheRight,
        const Offset(-50, 0),
      );
      await flick(tester, gesture, const Offset(-1, 12), time);

      expect(page(0), findsOneWidget);
      expect(changed, isEmpty);
    });
  });

  group('drags', () {
    testWidgets('a view takes drags unless it is told to take none', (
      tester,
    ) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: PageTurnView.builder(
            itemCount: 5,
            itemBuilder: (context, index) => TestPage(index, created),
            onPageChanged: changed.add,
          ),
        ),
      );

      await pullAndLetGo(tester, nearTheRight, const Offset(-300, 0));

      expect(changed, [1]);
    });

    testWidgets('a finger that goes out along the page and comes back has '
        'not moved a drag\'s distance along it', (tester) async {
      await tester.pumpWidget(view(preloadPages: 0));

      final gesture = await tester.startGesture(middle);
      await gesture.moveBy(const Offset(10, 0));
      await gesture.moveBy(const Offset(-10, 0));
      await gesture.moveBy(const Offset(-5, 0));
      await tester.pump();

      // No turn has started, so the page it would turn to is not built.
      expect(created, [0]);
      await gesture.up();
    });

    testWidgets('right to left, a drag toward the right turns on and one '
        'toward the left turns back', (tester) async {
      await tester.pumpWidget(view(textDirection: TextDirection.rtl));

      await pullAndLetGo(tester, nearTheLeft, const Offset(400, 0));
      expect(page(1), findsOneWidget);

      await pullAndLetGo(tester, nearTheRight, const Offset(-200, 0));
      expect(page(0), findsOneWidget);
      expect(changed, [1, 0]);
    });

    testWidgets('over a top hinge, a drag up turns on and one down turns '
        'back', (tester) async {
      await tester.pumpWidget(view(edge: PageTurnEdge.top));

      await pullAndLetGo(
        tester,
        const Offset(400, 520),
        const Offset(0, -300),
        claim: const Offset(0, -20),
      );
      expect(page(1), findsOneWidget);

      await pullAndLetGo(
        tester,
        const Offset(400, 80),
        const Offset(0, 200),
        claim: const Offset(0, 20),
      );
      expect(page(0), findsOneWidget);
      expect(changed, [1, 0]);
    });

    testWidgets('over a bottom hinge, a drag down turns on and one up turns '
        'back', (tester) async {
      await tester.pumpWidget(view(edge: PageTurnEdge.bottom));

      await pullAndLetGo(
        tester,
        const Offset(400, 80),
        const Offset(0, 300),
        claim: const Offset(0, 20),
      );
      expect(page(1), findsOneWidget);

      await pullAndLetGo(
        tester,
        const Offset(400, 520),
        const Offset(0, -200),
        claim: const Offset(0, -20),
      );
      expect(page(0), findsOneWidget);
      expect(changed, [1, 0]);
    });

    testWidgets('a drag turns nothing where there is no page to turn to', (
      tester,
    ) async {
      await tester.pumpWidget(view(itemCount: 1));

      await pullAndLetGo(tester, nearTheRight, const Offset(-500, 0));
      await pullAndLetGo(tester, nearTheLeft, const Offset(500, 0));

      expect(page(0), findsOneWidget);
      expect(created, [0]);
      expect(changed, isEmpty);
    });

    testWidgets('a drag goes the way of the movement that claims it', (
      tester,
    ) async {
      final controller = controllerOn(2);
      await tester.pumpWidget(view(controller: controller));

      // Claimed on its way toward the hinge, the finger goes a pixel back and
      // then on toward the hinge: the drag goes forward all along.
      final (gesture, start) = await pull(
        tester,
        nearTheRight,
        Offset.zero,
        claim: const Offset(-20, 0),
      );
      var time = start + slowly ~/ 10;
      await gesture.moveBy(const Offset(1, 0), timeStamp: time);
      for (var moved = 0; moved < 10; moved++) {
        time += slowly ~/ 10;
        await gesture.moveBy(const Offset(-40, 0), timeStamp: time);
      }
      await gesture.up(timeStamp: time + atRest);
      await tester.pumpAndSettle();

      expect(page(3), findsOneWidget);
      expect(changed, [3]);
    });

    testWidgets('a drag claimed going further along the hinge than away from '
        'it goes toward the hinge', (tester) async {
      final controller = controllerOn(2);
      await tester.pumpWidget(view(controller: controller));

      // The page lies flat while the finger goes out from the hinge, and
      // turns on as it comes back toward it.
      final (gesture, start) = await pull(
        tester,
        const Offset(400, 100),
        const Offset(100, 200),
        claim: const Offset(0, 40),
      );
      var time = start;
      for (var moved = 0; moved < 10; moved++) {
        time += slowly ~/ 10;
        await gesture.moveBy(const Offset(-30, 0), timeStamp: time);
      }
      await gesture.up(timeStamp: time + atRest);
      await tester.pumpAndSettle();

      expect(page(3), findsOneWidget);
      expect(changed, [3]);
    });

    testWidgets('a drag claimed going further away from the hinge than along '
        'it turns back', (tester) async {
      final controller = controllerOn(2);
      await tester.pumpWidget(view(controller: controller));

      await pullAndLetGo(
        tester,
        const Offset(100, 100),
        const Offset(200, 100),
        claim: const Offset(40, 20),
      );

      expect(page(1), findsOneWidget);
      expect(changed, [1]);
    });

    testWidgets('a drag during a turn ends it at once and turns the next', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));

      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await pullAndLetGo(tester, nearTheRight, const Offset(-500, 0));

      expect(page(2), findsOneWidget);
      expect(controller.page, 2);
      expect(changed, [1, 2]);
    });

    testWidgets('a jump made as a drag ends a turn takes over from the drag', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));
      controller.addListener(() {
        if (controller.page == 1) controller.jumpToPage(4);
      });

      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await pullAndLetGo(tester, nearTheRight, const Offset(-500, 0));

      expect(page(4), findsOneWidget);
      expect(controller.page, 4);
      expect(changed, [1, 4]);
    });

    testWidgets('a drag that turns no page lets a turn in progress run on', (
      tester,
    ) async {
      final controller = controllerOn(3);
      await tester.pumpWidget(view(controller: controller));

      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final (gesture, time) = await pull(
        tester,
        nearTheRight,
        const Offset(-500, 0),
      );
      expect(controller.page, 3);
      expect(changed, isEmpty);

      await gesture.up(timeStamp: time + atRest);
      await tester.pumpAndSettle();
      expect(controller.page, 4);
      expect(changed, [4]);
    });

    testWidgets('a turn from the controller takes over from a held drag', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));

      final (gesture, time) = await pull(
        tester,
        nearTheRight,
        const Offset(-300, 0),
      );
      controller.animateToPage(3);
      await tester.pump();
      // The finger's later moves and its letting go turn nothing.
      await gesture.moveBy(const Offset(200, 0), timeStamp: time + atRest);
      await gesture.up(timeStamp: time + atRest * 2);
      await tester.pumpAndSettle();

      expect(page(3), findsOneWidget);
      expect(controller.page, 3);
      expect(changed, [3]);
    });

    testWidgets('a page takes taps once a drag on it has fallen back', (
      tester,
    ) async {
      var presses = 0;
      await tester.pumpWidget(
        view(
          itemBuilder: (context, index) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => presses++,
            child: Center(child: Text('Page $index')),
          ),
        ),
      );

      await pullAndLetGo(tester, nearTheRight, const Offset(-150, 0));
      await tester.tapAt(middle);

      expect(page(0), findsOneWidget);
      expect(presses, 1);
    });

    testWidgets('a page held when the view is given a setting that breaks '
        'its rule lies flat and takes taps once the setting is mended', (
      tester,
    ) async {
      var presses = 0;
      Widget tapped({int preloadPages = 1}) => view(
        preloadPages: preloadPages,
        itemBuilder: (context, index) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => presses++,
          child: Center(child: Text('Page $index')),
        ),
      );
      await tester.pumpWidget(tapped());
      final (gesture, _) = await pull(
        tester,
        nearTheRight,
        const Offset(-300, 0),
      );

      await tester.pumpWidget(tapped(preloadPages: -1));
      expect(tester.takeException(), isRangeError);
      await tester.pumpWidget(tapped());
      await gesture.up();
      expect(tester.hasRunningAnimations, isFalse);
      expect(page(1), findsNothing);

      await tester.tapAt(middle);
      expect(presses, 1);
      expect(changed, isEmpty);
    });

    testWidgets('only the finger that starts a drag turns the page', (
      tester,
    ) async {
      await tester.pumpWidget(view());

      final (first, time) = await pull(
        tester,
        nearTheRight,
        const Offset(-100, 0),
      );
      final second = await tester.startGesture(middle);
      await second.moveBy(const Offset(-300, 0), timeStamp: time + atRest);
      await second.up(timeStamp: time + atRest);
      await first.up(timeStamp: time + atRest * 2);
      await tester.pumpAndSettle();

      expect(page(0), findsOneWidget);
      expect(changed, isEmpty);
    });

    testWidgets('a page whose finger is cancelled falls back', (tester) async {
      await tester.pumpWidget(view());

      final (gesture, _) = await pull(
        tester,
        nearTheRight,
        const Offset(-400, 0),
      );
      await gesture.cancel();
      await tester.pumpAndSettle();

      expect(page(0), findsOneWidget);
      expect(changed, isEmpty);
    });

    testWidgets('a drag claimed by a movement that comes to nothing goes '
        'forward', (tester) async {
      await tester.pumpWidget(view());
      final gesture = await tester.startGesture(middle);

      // Back and forth, which claims the drag; then a slip back, and a pull
      // forward.
      for (final dx in [10.0, -10.0, 10.0, -10.0, 3.0]) {
        await gesture.moveBy(Offset(dx, 0));
      }
      for (var moved = 0; moved < 10; moved++) {
        await gesture.moveBy(const Offset(-40, 0));
        await tester.pump();
      }
      await gesture.up();
      await tester.pumpAndSettle();

      expect(changed, [1]);
    });

    testWidgets('a drag takes its direction from its own movement, not that '
        'of a drag before it', (tester) async {
      await tester.pumpWidget(view(controller: controllerOn(4)));

      // On the last page, a drag forward has no page to turn to.
      await pullAndLetGo(tester, nearTheRight, const Offset(-400, 0));
      expect(changed, isEmpty);

      await pullAndLetGo(tester, nearTheLeft, const Offset(300, 0));
      expect(changed, [3]);
    });

    testWidgets('a finger put down while a page is dragged is left out until '
        'it lifts', (tester) async {
      final started = <int>[];
      await tester.pumpWidget(
        view(
          controller: controllerOn(2),
          onTurnStart: (turn) => started.add(turn.to),
        ),
      );
      final (dragging, time) = await pull(
        tester,
        nearTheRight,
        const Offset(-200, 0),
      );

      // A second finger lands and drags back, hard.
      final stray = await tester.startGesture(nearTheLeft);
      for (var moved = 0; moved < 10; moved++) {
        await stray.moveBy(const Offset(40, 0));
        await tester.pump();
      }
      await dragging.moveBy(const Offset(-200, 0), timeStamp: time);
      await dragging.up(timeStamp: time + atRest);
      await tester.pumpAndSettle();
      expect(changed, [3]);

      // Still down once the drag has ended, it turns nothing.
      for (var moved = 0; moved < 10; moved++) {
        await stray.moveBy(const Offset(-40, 0));
        await tester.pump();
      }
      await stray.up();
      await tester.pumpAndSettle();
      expect(started, [3]);
      expect(changed, [3]);
    });

    testWidgets('a trackpad\'s pan turns the page', (tester) async {
      await tester.pumpWidget(view());

      final (trackpad, time) = await pan(
        tester,
        nearTheRight,
        const Offset(-300, 0),
      );
      await trackpad.panZoomEnd(timeStamp: time + atRest);
      await tester.pumpAndSettle();

      expect(page(1), findsOneWidget);
      expect(changed, [1]);
    });

    testWidgets('a trackpad\'s pan begun while a finger holds the page turns '
        'nothing', (tester) async {
      await tester.pumpWidget(view());

      final (finger, time) = await pull(
        tester,
        nearTheRight,
        const Offset(-100, 0),
      );
      final trackpad = await tester.createGesture(
        kind: PointerDeviceKind.trackpad,
      );
      await trackpad.panZoomStart(middle);
      await trackpad.panZoomUpdate(
        middle,
        pan: const Offset(-300, 0),
        timeStamp: time + atRest,
      );
      await trackpad.panZoomEnd(timeStamp: time + atRest);
      await finger.up(timeStamp: time + atRest * 2);
      await tester.pumpAndSettle();

      expect(page(0), findsOneWidget);
      expect(changed, isEmpty);
    });

    testWidgets('a finger put down while a trackpad\'s pan holds the page '
        'turns nothing', (tester) async {
      await tester.pumpWidget(view());

      final (trackpad, time) = await pan(
        tester,
        nearTheRight,
        const Offset(-100, 0),
      );
      final finger = await tester.startGesture(middle);
      await finger.moveBy(const Offset(-300, 0), timeStamp: time + atRest);
      await finger.up(timeStamp: time + atRest);
      await trackpad.panZoomEnd(timeStamp: time + atRest * 2);
      await tester.pumpAndSettle();

      expect(page(0), findsOneWidget);
      expect(changed, isEmpty);
    });

    group('a view that loses its size', () {
      Widget sized(
        double width, {
        ValueChanged<PageTurnEndDetails>? onTurnEnd,
      }) => Center(
        child: SizedBox(
          width: width,
          height: 600,
          child: view(onTurnEnd: onTurnEnd),
        ),
      );

      testWidgets('ends a held turn, fallen back, once the frame it loses its '
          'size in is done, and the rest of the drag turns nothing', (
        tester,
      ) async {
        final ended = <PageTurnEndDetails>[];
        await tester.pumpWidget(sized(800, onTurnEnd: ended.add));
        final (gesture, time) = await pull(
          tester,
          nearTheRight,
          const Offset(-400, 0),
        );

        await tester.pumpWidget(sized(0, onTurnEnd: ended.add));
        expect(ended.map((details) => details.completed), [false]);
        expect(tester.hasRunningAnimations, isFalse);

        await tester.pumpWidget(sized(800, onTurnEnd: ended.add));
        await gesture.moveBy(const Offset(-50, 0), timeStamp: time + atRest);
        await gesture.up(timeStamp: time + atRest * 2);
        await tester.pumpAndSettle();
        expect(page(0), findsOneWidget);
        expect(page(1), findsNothing);
        expect(ended, hasLength(1));
        expect(changed, isEmpty);
      });

      testWidgets('turns nothing for a drag claimed while it has no size', (
        tester,
      ) async {
        await tester.pumpWidget(sized(800));
        final gesture = await tester.startGesture(nearTheRight);

        await tester.pumpWidget(sized(0));
        await gesture.moveBy(const Offset(-10, 0));
        await gesture.moveBy(const Offset(-10, 0));
        await tester.pumpWidget(sized(800));
        for (var moved = 0; moved < 10; moved++) {
          await gesture.moveBy(const Offset(-40, 0));
          await tester.pump();
        }

        expect(page(1), findsNothing);
        await gesture.up();
        await tester.pumpAndSettle();
        expect(changed, isEmpty);
      });
    });

    testWidgets('a view drawn at half its size turns its page by the '
        'finger\'s move on the page as it is laid out', (tester) async {
      // The view is laid out 800 by 600 and drawn 400 by 300, from the top
      // left of the screen. A finger's 10 on the screen is 20 on the page,
      // which is 800 long. Accepted 350 across the screen, 700 on the page, a
      // page let go turns on once the finger has come 210 on the page from
      // there, 105 on the screen: 95 is short of it, and 115 past it.
      Widget scaled() => Align(
        alignment: Alignment.topLeft,
        child: Transform.scale(
          scale: 0.5,
          alignment: Alignment.topLeft,
          child: view(),
        ),
      );
      await tester.pumpWidget(scaled());

      await pullAndLetGo(tester, const Offset(350, 150), const Offset(-95, 0));
      expect(page(0), findsOneWidget);

      await pullAndLetGo(tester, const Offset(350, 150), const Offset(-115, 0));
      expect(page(1), findsOneWidget);
      expect(changed, [1]);
    });

    testWidgets('a view turned on its side goes by the finger\'s move on '
        'the page as it is laid out', (tester) async {
      // A quarter turn clockwise: the hinge lies along the top of the
      // screen, so a drag down goes away from it and a drag up toward it.
      final controller = controllerOn(1);
      await tester.pumpWidget(
        RotatedBox(quarterTurns: 1, child: view(controller: controller)),
      );

      await pullAndLetGo(
        tester,
        const Offset(400, 100),
        const Offset(0, 300),
        claim: const Offset(0, 20),
      );
      expect(changed, [0]);

      await pullAndLetGo(
        tester,
        const Offset(400, 500),
        const Offset(0, -300),
        claim: const Offset(0, -20),
      );
      expect(changed, [0, 1]);
    });

    testWidgets('a held page goes on turning when the view changes size', (
      tester,
    ) async {
      Widget sized(double width) => Center(
        child: SizedBox(width: width, height: 600, child: view()),
      );
      await tester.pumpWidget(sized(800));
      final (gesture, time) = await pull(
        tester,
        nearTheRight,
        const Offset(-100, 0),
      );

      // Half as long, the page has come as far for half the pull.
      await tester.pumpWidget(sized(400));
      await tester.pump();
      await gesture.moveBy(const Offset(-60, 0), timeStamp: time + atRest);
      await tester.pump();
      await gesture.up(timeStamp: time + atRest * 2);
      await tester.pumpAndSettle();

      expect(page(1), findsOneWidget);
      expect(changed, [1]);
    });

    testWidgets('the turn of a page held when the pages\' hinge changes is '
        'dropped', (tester) async {
      await tester.pumpWidget(view());

      final (gesture, time) = await pull(
        tester,
        nearTheRight,
        const Offset(-400, 0),
      );
      expect(page(1), findsOneWidget);

      // In the frame of the change the page lies flat again, with no turn
      // left to run.
      await tester.pumpWidget(view(textDirection: TextDirection.rtl));
      expect(page(0), findsOneWidget);
      expect(page(1), findsNothing);
      expect(tester.hasRunningAnimations, isFalse);

      // The finger's later moves and its letting go turn nothing.
      await gesture.moveBy(const Offset(-100, 0), timeStamp: time + atRest);
      await gesture.up(timeStamp: time + atRest * 2);
      await tester.pumpAndSettle();
      expect(page(0), findsOneWidget);
      expect(changed, isEmpty);
    });

    testWidgets('a held page follows the drag settings the view has when it '
        'is let go', (tester) async {
      await tester.pumpWidget(view());

      final (gesture, time) = await pull(
        tester,
        nearTheRight,
        const Offset(-250, 0),
      );
      await tester.pumpWidget(
        view(drag: const PageTurnDrag(dragProgressThreshold: 0.9)),
      );
      await gesture.up(timeStamp: time + atRest);
      await tester.pumpAndSettle();

      expect(page(0), findsOneWidget);
      expect(changed, isEmpty);
    });
  });

  group('the check of the drag\'s settings', () {
    for (final (name, drag, setting) in const [
      (
        'a drag box of no length',
        PageTurnDrag(dragBoxFraction: 0),
        'dragBoxFraction',
      ),
      (
        'an endless drag box',
        PageTurnDrag(dragBoxFraction: double.infinity),
        'dragBoxFraction',
      ),
      (
        'a progress threshold of 0',
        PageTurnDrag(dragProgressThreshold: 0),
        'dragProgressThreshold',
      ),
      (
        'a progress threshold over 1',
        PageTurnDrag(dragProgressThreshold: 1.1),
        'dragProgressThreshold',
      ),
      (
        'a progress threshold that is not a number',
        PageTurnDrag(dragProgressThreshold: double.nan),
        'dragProgressThreshold',
      ),
      ('a flick speed of 0', PageTurnDrag(flickSpeed: 0), 'flickSpeed'),
      (
        'an endless flick speed',
        PageTurnDrag(flickSpeed: double.infinity),
        'flickSpeed',
      ),
      (
        'a free-edge grip under 0',
        PageTurnDrag(freeEdgeGrip: -0.1),
        'freeEdgeGrip',
      ),
      (
        'a free-edge grip over 1',
        PageTurnDrag(freeEdgeGrip: 1.1),
        'freeEdgeGrip',
      ),
      (
        'a free-edge grip that is not a number',
        PageTurnDrag(freeEdgeGrip: double.nan),
        'freeEdgeGrip',
      ),
      ('a speed-up limit under 1', PageTurnDrag(maxSpeedUp: 0.9), 'maxSpeedUp'),
      (
        'a speed-up limit that is not a number',
        PageTurnDrag(maxSpeedUp: double.nan),
        'maxSpeedUp',
      ),
      (
        'a lean limit under 0',
        PageTurnDrag(maxLeanAngle: -0.1),
        'maxLeanAngle',
      ),
      (
        'a lean limit over 90',
        PageTurnDrag(maxLeanAngle: 90.1),
        'maxLeanAngle',
      ),
      (
        'a lean limit that is not a number',
        PageTurnDrag(maxLeanAngle: double.nan),
        'maxLeanAngle',
      ),
    ]) {
      testWidgets('rejects $name, naming the setting', (tester) async {
        final namesIt = isArgumentError.having(
          (error) => error.name,
          'name',
          setting,
        );
        expect(drag.validate, throwsA(namesIt));

        await tester.pumpWidget(view(drag: drag));
        expect(tester.takeException(), namesIt);
      });
    }

    test('names the first setting that breaks its rule, in the order the '
        'settings are checked', () {
      Matcher names(String setting) => throwsA(
        isArgumentError.having((error) => error.name, 'name', setting),
      );

      expect(
        const PageTurnDrag(
          dragBoxFraction: 0,
          dragProgressThreshold: 0,
          flickSpeed: 0,
          maxSpeedUp: 0,
        ).validate,
        names('dragBoxFraction'),
      );
      expect(
        const PageTurnDrag(
          dragProgressThreshold: 0,
          flickSpeed: 0,
          maxSpeedUp: 0,
        ).validate,
        names('dragProgressThreshold'),
      );
      expect(
        const PageTurnDrag(
          flickSpeed: 0,
          freeEdgeGrip: -1,
          maxSpeedUp: 0,
        ).validate,
        names('flickSpeed'),
      );
      expect(
        const PageTurnDrag(freeEdgeGrip: -1, maxSpeedUp: 0).validate,
        names('freeEdgeGrip'),
      );
      expect(
        const PageTurnDrag(maxSpeedUp: 0, maxLeanAngle: -1).validate,
        names('maxSpeedUp'),
      );
    });

    test('accepts a progress threshold of 1, a free-edge grip of 1 and a '
        'speed-up with no limit', () {
      const PageTurnDrag(
        dragProgressThreshold: 1,
        freeEdgeGrip: 1,
        maxSpeedUp: double.infinity,
      ).validate();
    });
  });

  group('the drag\'s settings as a value', () {
    const custom = PageTurnDrag(
      dragCurve: Curves.easeIn,
      dragBoxFraction: 0.5,
      dragProgressThreshold: 0.4,
      flickSpeed: 0.2,
      freeEdgeGrip: 0.15,
      maxSpeedUp: 3.5,
      maxLeanAngle: 45.5,
    );
    // Each setting: its name, how it is read, a value other than custom's,
    // and custom with that value.
    final settings =
        <(String, Object Function(PageTurnDrag), Object, PageTurnDrag)>[
          (
            'dragCurve',
            (drag) => drag.dragCurve,
            Curves.decelerate,
            custom.copyWith(dragCurve: Curves.decelerate),
          ),
          (
            'dragBoxFraction',
            (drag) => drag.dragBoxFraction,
            0.6,
            custom.copyWith(dragBoxFraction: 0.6),
          ),
          (
            'dragProgressThreshold',
            (drag) => drag.dragProgressThreshold,
            0.5,
            custom.copyWith(dragProgressThreshold: 0.5),
          ),
          (
            'flickSpeed',
            (drag) => drag.flickSpeed,
            0.3,
            custom.copyWith(flickSpeed: 0.3),
          ),
          (
            'freeEdgeGrip',
            (drag) => drag.freeEdgeGrip,
            0.25,
            custom.copyWith(freeEdgeGrip: 0.35),
          ),
          (
            'maxSpeedUp',
            (drag) => drag.maxSpeedUp,
            4.0,
            custom.copyWith(maxSpeedUp: 4),
          ),
          (
            'maxLeanAngle',
            (drag) => drag.maxLeanAngle,
            60.0,
            custom.copyWith(maxLeanAngle: 60),
          ),
        ];

    test('copyWith replaces the setting given and keeps every other', () {
      expect(custom.copyWith(), custom);
      for (final (name, _, value, copy) in settings) {
        for (final (other, read, _, _) in settings) {
          expect(
            read(copy),
            other == name ? value : read(custom),
            reason: '$name changed: $other',
          );
        }
      }
    });

    test(
      'drags with the same settings are equal and hash alike, and drags '
      'that differ in any one setting are not equal and hash differently',
      () {
        // Made as the program runs, so it is another object than [custom].
        final same = const PageTurnDrag().copyWith(
          dragCurve: Curves.easeIn,
          dragBoxFraction: 0.5,
          dragProgressThreshold: 0.4,
          flickSpeed: 0.2,
          freeEdgeGrip: 0.15,
          maxSpeedUp: 3.5,
          maxLeanAngle: 45.5,
        );
        expect(identical(same, custom), isFalse);
        expect(same, custom);
        expect(same.hashCode, custom.hashCode);
        for (final (name, _, _, copy) in settings) {
          expect(copy, isNot(custom), reason: name);
          expect(copy.hashCode, isNot(custom.hashCode), reason: name);
        }
      },
    );

    test('toString names each setting with its value', () {
      expect(
        custom.toString(),
        'PageTurnDrag(dragCurve: ${Curves.easeIn}, dragBoxFraction: 0.5, '
        'dragProgressThreshold: 0.4, flickSpeed: 0.2, freeEdgeGrip: 0.15, '
        'maxSpeedUp: 3.5, maxLeanAngle: 45.5)',
      );
    });
  });

  group('drags and scrolling', () {
    testWidgets('a page that scrolls across it takes the drags across it and '
        'leaves the view those along it', (tester) async {
      await tester.pumpWidget(
        view(itemBuilder: (context, index) => lines(index)),
      );

      await pullAndLetGo(
        tester,
        middle,
        const Offset(0, -300),
        claim: const Offset(0, -40),
      );
      expect(find.text('Page 0 line 0'), findsNothing);
      expect(find.text('Page 0 line 10'), findsOneWidget);
      expect(changed, isEmpty);

      await pullAndLetGo(tester, nearTheRight, const Offset(-300, 0));
      expect(find.text('Page 1 line 0'), findsOneWidget);
      expect(changed, [1]);
    });

    testWidgets('a page that scrolls along it takes the drags along it', (
      tester,
    ) async {
      final list = ScrollController();
      addTearDown(list.dispose);
      await tester.pumpWidget(
        view(
          preloadPages: 0,
          itemBuilder: (context, index) =>
              lines(index, direction: Axis.horizontal, controller: list),
        ),
      );

      await pullAndLetGo(tester, nearTheRight, const Offset(-300, 0));

      expect(list.offset, greaterThan(0));
      expect(changed, isEmpty);
    });

    testWidgets('in a list that scrolls along the page, the view takes the '
        'drags along it', (tester) async {
      final list = ScrollController();
      addTearDown(list.dispose);
      await tester.pumpWidget(viewInList(list, Axis.horizontal));

      await pullAndLetGo(tester, const Offset(500, 300), const Offset(-300, 0));

      expect(list.offset, 0);
      expect(page(1), findsOneWidget);
      expect(changed, [1]);
    });

    testWidgets('in a list that scrolls along the page, a view shown at twice '
        'its size takes the drags along it as the list would, by their '
        'length on the screen', (tester) async {
      final list = ScrollController();
      addTearDown(list.dispose);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: ListView(
            controller: list,
            scrollDirection: Axis.horizontal,
            children: [
              Transform.scale(
                scale: 2,
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 300,
                  height: 200,
                  child: PageTurnView.builder(
                    itemCount: 5,
                    itemBuilder: (context, index) => TestPage(index, created),
                    onPageChanged: changed.add,
                  ),
                ),
              ),
              const SizedBox(width: 1200, height: 1200),
            ],
          ),
        ),
      );

      // The list hit-tests the view within its laid-out width, 300.
      await pullAndLetGo(tester, const Offset(250, 300), const Offset(-200, 0));

      expect(list.offset, 0);
      expect(changed, [1]);
    });

    testWidgets('in a list that scrolls along the page, the list takes the '
        'drags along it that have no page to turn toward', (tester) async {
      for (final (controller, maxTurnTo) in [
        (controllerOn(4), null),
        (controllerOn(), (int page) => 0.0),
      ]) {
        final list = ScrollController();
        addTearDown(list.dispose);
        await tester.pumpWidget(
          viewInList(
            list,
            Axis.horizontal,
            controller: controller,
            maxTurnTo: maxTurnTo,
          ),
        );

        await pullAndLetGo(
          tester,
          const Offset(500, 300),
          const Offset(-300, 0),
        );

        expect(list.offset, greaterThan(0));
        await tester.pumpWidget(const SizedBox());
      }
      expect(changed, isEmpty);
    });

    testWidgets('in a list that scrolls along the page, the view takes the '
        'drags along it at the device\'s own touch slop', (tester) async {
      final list = ScrollController();
      addTearDown(list.dispose);
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData.fromView(tester.view).copyWith(
            gestureSettings: const DeviceGestureSettings(touchSlop: 4),
          ),
          child: viewInList(list, Axis.horizontal),
        ),
      );

      // The first move is past the device's slop of 4, and short of the
      // 8 a pan takes on that device and the 18 a touch takes on others.
      final gesture = await tester.startGesture(const Offset(500, 300));
      var time = Duration.zero;
      for (final step in [-5.0, ...List.filled(10, -30.0)]) {
        time += const Duration(milliseconds: 100);
        await gesture.moveBy(Offset(step, 0), timeStamp: time);
        await tester.pump();
      }
      await gesture.up(timeStamp: time + atRest);
      await tester.pumpAndSettle();

      expect(list.offset, 0);
      expect(changed, [1]);
    });

    testWidgets('in a list that scrolls along the page, the view takes a '
        'trackpad\'s pan along it', (tester) async {
      final list = ScrollController();
      addTearDown(list.dispose);
      await tester.pumpWidget(viewInList(list, Axis.horizontal));

      final (trackpad, time) = await pan(
        tester,
        const Offset(500, 300),
        const Offset(-300, 0),
      );
      await trackpad.panZoomEnd(timeStamp: time + atRest);
      await tester.pumpAndSettle();

      expect(list.offset, 0);
      expect(changed, [1]);
    });

    testWidgets('in a list that scrolls across the page, the list takes the '
        'drags across it', (tester) async {
      final list = ScrollController();
      addTearDown(list.dispose);
      await tester.pumpWidget(viewInList(list, Axis.vertical));

      await pullAndLetGo(
        tester,
        const Offset(400, 300),
        const Offset(0, -200),
        claim: const Offset(0, -40),
      );

      expect(list.offset, greaterThan(0));
      expect(page(0), findsOneWidget);
      expect(changed, isEmpty);
    });

    /// Presses the mouse at [at] and moves it by each of [steps], ten
    /// milliseconds apart. Gives the mouse and the time of its last move.
    Future<(TestGesture, Duration)> dragMouse(
      WidgetTester tester,
      Offset at,
      Iterable<Offset> steps,
    ) async {
      final mouse = await tester.startGesture(
        at,
        kind: PointerDeviceKind.mouse,
      );
      var time = Duration.zero;
      for (final step in steps) {
        time += const Duration(milliseconds: 10);
        await mouse.moveBy(step, timeStamp: time);
      }
      await tester.pump();
      return (mouse, time);
    }

    /// Drags the mouse from [at] 300 to the left and lets it go at rest:
    /// setting out a pixel at a time, as a real one does, then on far enough
    /// to turn a page it holds.
    Future<void> dragMouseAlong(WidgetTester tester, Offset at) async {
      final (mouse, time) = await dragMouse(tester, at, [
        ...List.filled(10, const Offset(-1, 0)),
        ...List.filled(10, const Offset(-29, 0)),
      ]);
      await mouse.up(timeStamp: time + atRest);
      await tester.pumpAndSettle();
    }

    group('a mouse, where scrolling widgets take no mouse drags,', () {
      testWidgets('turns no page until it has moved a finger\'s distance '
          'along the page', (tester) async {
        await tester.pumpWidget(view(preloadPages: 0));

        // A finger's drag along the page is claimed past 18, and its turn
        // starts as it is claimed.
        final (mouse, time) = await dragMouse(
          tester,
          nearTheRight,
          List.filled(18, const Offset(-1, 0)),
        );
        expect(created, [0]);

        await mouse.moveBy(const Offset(-1, 0), timeStamp: time);
        await tester.pump();
        expect(created, [0, 1]);
        await mouse.up(timeStamp: time + atRest);
        await tester.pumpAndSettle();
      });

      testWidgets('leaves a click that drifts to the widget it is on', (
        tester,
      ) async {
        var presses = 0;
        await tester.pumpWidget(
          view(
            itemBuilder: (context, index) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => presses++,
              child: Center(child: Text('Page $index')),
            ),
          ),
        );

        final (mouse, time) = await dragMouse(
          tester,
          middle,
          List.filled(10, const Offset(-1, 0)),
        );
        await mouse.up(timeStamp: time);
        await tester.pumpAndSettle();

        expect(presses, 1);
        expect(changed, isEmpty);
      });

      testWidgets('turns the page the way it is dragged, whichever way its '
          'first pixels went', (tester) async {
        final controller = controllerOn(2);
        await tester.pumpWidget(view(controller: controller));

        // A pixel each way as the button goes down, then toward the hinge.
        var (mouse, time) = await dragMouse(tester, nearTheRight, [
          const Offset(1, 0),
          const Offset(-1, 0),
          const Offset(1, 0),
          const Offset(1, 0),
          ...List.filled(40, const Offset(-10, 0)),
        ]);
        await mouse.up(timeStamp: time + atRest);
        await tester.pumpAndSettle();
        expect(changed, [3]);

        // A pixel toward the hinge and one across, then away from the hinge.
        (mouse, time) = await dragMouse(tester, nearTheLeft, [
          const Offset(-1, 0),
          const Offset(0, 1),
          ...List.filled(40, const Offset(10, 0)),
        ]);
        await mouse.up(timeStamp: time + atRest);
        await tester.pumpAndSettle();
        expect(changed, [3, 2]);
      });
    });

    group('a mouse drag along the page that starts on text to select', () {
      late String? selected;

      /// A view whose pages are text to select, under [behavior].
      Widget viewOfText(ScrollBehavior behavior) {
        selected = null;
        final focusNodes = [for (var page = 0; page < 5; page++) FocusNode()];
        final entry = OverlayEntry(
          builder: (context) => view(
            itemBuilder: (context, index) => SelectableRegion(
              focusNode: focusNodes[index],
              selectionControls: emptyTextSelectionControls,
              onSelectionChanged: (content) => selected = content?.plainText,
              child: Center(child: Text('Page $index')),
            ),
          ),
        );
        addTearDown(() {
          entry
            ..remove()
            ..dispose();
          for (final focusNode in focusNodes) {
            focusNode.dispose();
          }
        });
        return Directionality(
          textDirection: TextDirection.ltr,
          child: ScrollConfiguration(
            behavior: behavior,
            child: Overlay(initialEntries: [entry]),
          ),
        );
      }

      testWidgets('selects the text, where scrolling widgets take no mouse '
          'drags', (tester) async {
        await tester.pumpWidget(viewOfText(const ScrollBehavior()));

        await dragMouseAlong(
          tester,
          tester.getCenter(page(0)) + const Offset(40, 0),
        );

        expect(selected, isNotEmpty);
        expect(page(0), findsOneWidget);
        expect(changed, isEmpty);
      });

      testWidgets('turns the page, where scrolling widgets take mouse '
          'drags', (tester) async {
        await tester.pumpWidget(
          viewOfText(
            const ScrollBehavior().copyWith(
              dragDevices: {PointerDeviceKind.mouse},
            ),
          ),
        );

        await dragMouseAlong(
          tester,
          tester.getCenter(page(0)) + const Offset(40, 0),
        );

        expect(selected, isNull);
        expect(page(1), findsOneWidget);
        expect(changed, [1]);
      });
    });

    group('in a page view that drags with a mouse', () {
      final mouseToo = const ScrollBehavior().copyWith(
        dragDevices: {PointerDeviceKind.touch, PointerDeviceKind.mouse},
      );

      /// Drags the mouse along the view, the first page of a page view, with
      /// [around] the page view's [ScrollConfiguration] and [ofThePageView]
      /// its own behavior. Gives whether the page view scrolled.
      Future<bool> dragInPageView(
        WidgetTester tester, {
        required ScrollBehavior around,
        ScrollBehavior? ofThePageView,
      }) async {
        final pages = PageController();
        addTearDown(pages.dispose);
        var scrolled = false;
        pages.addListener(() => scrolled = true);
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: ScrollConfiguration(
              behavior: around,
              child: PageView(
                controller: pages,
                scrollBehavior: ofThePageView,
                children: [
                  PageTurnView.builder(
                    itemCount: 5,
                    itemBuilder: (context, index) => TestPage(index, created),
                    onPageChanged: changed.add,
                  ),
                  const SizedBox(),
                ],
              ),
            ),
          ),
        );
        await dragMouseAlong(tester, nearTheRight);
        return scrolled;
      }

      testWidgets('the view takes a mouse drag along it, where the mouse is '
          'set around both', (tester) async {
        expect(await dragInPageView(tester, around: mouseToo), isFalse);
        expect(changed, [1]);
      });

      testWidgets('the page view takes a mouse drag along the view, where the '
          'mouse is set in the page view\'s own behavior alone', (
        tester,
      ) async {
        expect(
          await dragInPageView(
            tester,
            around: const ScrollBehavior(),
            ofThePageView: mouseToo,
          ),
          isTrue,
        );
        expect(changed, isEmpty);
      });
    });
  });

  group('with no drag', () {
    testWidgets('a drag turns nothing and builds no other page', (
      tester,
    ) async {
      await tester.pumpWidget(view(drag: null, preloadPages: 0));

      await pullAndLetGo(tester, nearTheRight, const Offset(-500, 0));

      expect(page(0), findsOneWidget);
      expect(created, [0]);
      expect(changed, isEmpty);
    });

    testWidgets('a drag reaches a scrolling list around the view', (
      tester,
    ) async {
      final list = ScrollController();
      addTearDown(list.dispose);
      await tester.pumpWidget(viewInList(list, Axis.horizontal, drag: null));

      await pullAndLetGo(tester, const Offset(500, 300), const Offset(-300, 0));

      expect(list.offset, greaterThan(0));
      expect(page(0), findsOneWidget);
    });

    testWidgets('the controller turns the pages', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller, drag: null));

      controller.nextPage();
      await tester.pumpAndSettle();

      expect(page(1), findsOneWidget);
      expect(changed, [1]);
    });

    testWidgets('a screen reader is offered no scroll actions', (tester) async {
      final controller = controllerOn(2);
      await tester.pumpWidget(view(controller: controller, drag: null));

      for (final action in [
        SemanticsAction.scrollLeft,
        SemanticsAction.scrollRight,
        SemanticsAction.scrollUp,
        SemanticsAction.scrollDown,
      ]) {
        expect(offering(action), findsNothing);
      }
    });

    testWidgets('never asks maxTurnTo, built or turned', (tester) async {
      final controller = controllerOn(2);
      final asked = <int>[];
      await tester.pumpWidget(
        view(
          controller: controller,
          drag: null,
          maxTurnTo: (page) {
            asked.add(page);
            return 1;
          },
        ),
      );

      controller.nextPage();
      await tester.pumpAndSettle();

      expect(page(3), findsOneWidget);
      expect(asked, isEmpty);
    });

    testWidgets('a page held when the drag is taken away falls back', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));

      final (gesture, time) = await pull(
        tester,
        nearTheRight,
        const Offset(-400, 0),
      );
      expect(page(1), findsOneWidget);

      await tester.pumpWidget(view(controller: controller, drag: null));
      await tester.pumpAndSettle();
      expect(page(0), findsOneWidget);
      expect(page(1), findsNothing);
      expect(controller.page, 0);

      // The finger's later moves and its letting go turn nothing.
      await gesture.moveBy(const Offset(-100, 0), timeStamp: time + atRest);
      await gesture.up(timeStamp: time + atRest * 2);
      await tester.pumpAndSettle();
      expect(page(0), findsOneWidget);
      expect(changed, isEmpty);
    });
  });

  group('maxTurnTo', () {
    double Function(int) limit(double value) =>
        (page) => value;

    testWidgets('at 1 the reader turns the page', (tester) async {
      await tester.pumpWidget(view(maxTurnTo: limit(1)));

      await pullAndLetGo(tester, nearTheRight, const Offset(-250, 0));

      expect(page(1), findsOneWidget);
      expect(changed, [1]);
    });

    testWidgets('at 0 a drag leaves the page flat', (tester) async {
      await tester.pumpWidget(view(maxTurnTo: limit(0), preloadPages: 0));

      final (gesture, time) = await pull(
        tester,
        nearTheRight,
        const Offset(-500, 0),
      );
      // No turn is in progress: the page beneath is not built.
      expect(created, [0]);
      await gesture.up(timeStamp: time + atRest);
      await tester.pumpAndSettle();

      expect(page(0), findsOneWidget);
      expect(changed, isEmpty);
    });

    testWidgets('between 0 and 1 a drag turns the page and it falls back', (
      tester,
    ) async {
      await tester.pumpWidget(view(maxTurnTo: limit(0.2)));

      final (gesture, time) = await pull(
        tester,
        nearTheRight,
        const Offset(-650, 0),
      );
      expect(page(0), findsOneWidget);
      expect(page(1), findsOneWidget);
      await gesture.up(timeStamp: time + atRest);
      await tester.pumpAndSettle();

      expect(page(0), findsOneWidget);
      expect(page(1), findsNothing);
      expect(changed, isEmpty);
    });

    testWidgets('limits a drag back toward the page before', (tester) async {
      final controller = controllerOn(2);
      await tester.pumpWidget(
        view(controller: controller, maxTurnTo: limit(0.2)),
      );

      final (gesture, time) = await pull(
        tester,
        nearTheLeft,
        const Offset(500, 0),
      );
      expect(page(1), findsOneWidget);
      expect(page(2), findsOneWidget);
      await gesture.up(timeStamp: time + atRest);
      await tester.pumpAndSettle();

      expect(page(2), findsOneWidget);
      expect(page(1), findsNothing);
      expect(changed, isEmpty);
    });

    testWidgets('a flick does not turn a page past its limit', (tester) async {
      await tester.pumpWidget(view(maxTurnTo: limit(0.5)));

      await tester.flingFrom(nearTheRight, const Offset(-300, 0), 2000);
      await tester.pumpAndSettle();

      expect(page(0), findsOneWidget);
      expect(changed, isEmpty);
    });

    group('changed while a finger holds the page', () {
      // Pulled 400 from near the right, the page is about 0.56 of the way.
      const by = Offset(-400, 0);
      for (final (from, to, turnsOn, heldAs) in const [
        (1.0, 0.3, false, 'as it is with 0.3 from the start'),
        (1.0, 0.0, false, 'flat, as it is as the drag is claimed'),
        (0.3, 1.0, true, 'as it is with 1.0 from the start'),
      ]) {
        testWidgets('from $from to $to, the page is held $heldAs, and '
            '${turnsOn ? 'turns on' : 'falls back'} when let go', (
          tester,
        ) async {
          final key = GlobalKey();
          var limit = from;
          Widget limited() => RepaintBoundary(
            key: key,
            child: view(maxTurnTo: (page) => limit, itemBuilder: marked),
          );
          await tester.pumpWidget(limited());
          final (gesture, time) = await pull(tester, nearTheRight, by);
          limit = to;
          await tester.pumpWidget(limited());
          final held = await pixelsOf(tester, key);
          await gesture.up(timeStamp: time + atRest);
          await tester.pumpAndSettle();
          expect(changed, turnsOn ? [1] : isEmpty);

          await tester.pumpWidget(const SizedBox());
          // A drag toward a page the limit is 0 for is not claimed, so the
          // page held flat is drawn as a page held as its drag is claimed,
          // not yet pulled.
          final expected = to == 0
              ? await heldPixels(
                  tester,
                  view(itemBuilder: marked),
                  nearTheRight,
                  Offset.zero,
                  claim: const Offset(-20, 0),
                )
              : await heldPixels(
                  tester,
                  view(maxTurnTo: (page) => to, itemBuilder: marked),
                  nearTheRight,
                  by,
                );
          expect(held, equals(expected));
        });
      }
    });

    testWidgets('a limited page is drawn turned as far as its limit', (
      tester,
    ) async {
      const by = Offset(-650, 0);
      final held = await heldPixels(
        tester,
        view(maxTurnTo: (page) => 0.2, itemBuilder: marked),
        nearTheRight,
        by,
      );

      final (drag, turn) = dragged(nearTheRight, by);
      expect(turn.progress, greaterThan(0.2));
      final engine = await engineFrame(
        tester,
        flat: markedPage(1),
        face: markedPage(0),
        progress: 0.2,
        fingerStart: drag.fingerStart,
        fingerAcross: drag.fingerAcross,
        leanAngle: turn.leanAngle,
      );
      expect(held, equals(engine));
    });

    testWidgets('a page held at its limit leans as the pull changes its '
        'slant', (tester) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: view(maxTurnTo: (page) => 0.2),
        ),
      );
      final (gesture, time) = await pull(
        tester,
        nearTheRight,
        const Offset(-650, 0),
      );
      final straight = await pixelsOf(tester, key);

      await gesture.moveBy(const Offset(0, 200), timeStamp: time + atRest);
      await tester.pump();

      expect(await pixelsOf(tester, key), isNot(equals(straight)));

      await gesture.up(timeStamp: time + atRest * 2);
      await tester.pumpAndSettle();
    });

    testWidgets('a screen reader is offered a scroll action only toward a '
        'page where it gives 1', (tester) async {
      final controller = controllerOn(1);
      await tester.pumpWidget(
        view(controller: controller, maxTurnTo: (page) => 0.9),
      );
      expect(offering(SemanticsAction.scrollLeft), findsNothing);
      expect(offering(SemanticsAction.scrollRight), findsNothing);

      await tester.pumpWidget(
        view(controller: controller, maxTurnTo: (page) => page == 2 ? 1 : 0.9),
      );
      expect(offering(SemanticsAction.scrollRight), findsNothing);
      tester.semantics.scrollLeft(
        scrollable: offering(SemanticsAction.scrollLeft),
      );
      await tester.pumpAndSettle();
      expect(changed, [2]);
    });

    testWidgets('does not limit the controller', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(
        view(controller: controller, maxTurnTo: limit(0)),
      );

      controller.nextPage();
      await tester.pumpAndSettle();
      controller.jumpToPage(3);
      await tester.pump();

      expect(controller.page, 3);
      expect(changed, [1, 3]);
    });

    for (final value in [-0.1, 1.1, double.nan]) {
      testWidgets('rejects $value as the view is built', (tester) async {
        await tester.pumpWidget(view(maxTurnTo: (page) => value));

        expect(
          tester.takeException(),
          isArgumentError.having((error) => error.name, 'name', 'maxTurnTo'),
        );
        expect(page(0), findsNothing);
      });
    }
  });
}
