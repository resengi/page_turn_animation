import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:page_turn_animation/page_turn_animation.dart';

import 'page_turn_view_harness.dart';

void main() {
  useViewHarness();

  group('drawing a turn', () {
    testWidgets('a turn that runs on its own is drawn as the engine draws '
        'it, forward and back, in the view\'s own time and curve', (
      tester,
    ) async {
      // The view's pixels [elapsed] into the turn from page 0 to page 1, or
      // back from page 1 to page 0.
      Future<Uint8List> turning(Duration elapsed, {required bool back}) async {
        final controller = controllerOn(back ? 1 : 0);
        final key = GlobalKey();
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: RepaintBoundary(
              key: key,
              child: PageTurnView.builder(
                controller: controller,
                itemCount: 5,
                itemBuilder: marked,
              ),
            ),
          ),
        );
        back ? controller.previousPage() : controller.nextPage();
        await tester.pump();
        await tester.pump(elapsed);
        final pixels = await pixelsOf(tester, key);
        await tester.pumpWidget(const SizedBox());
        return pixels;
      }

      // A turn takes 650 milliseconds and follows Curves.decelerate.
      for (final milliseconds in [130, 325, 520]) {
        final elapsed = Duration(milliseconds: milliseconds);
        final progress = Curves.decelerate.transform(milliseconds / 650);
        for (final back in [false, true]) {
          final engine = await engineFrame(
            tester,
            flat: markedPage(1),
            face: markedPage(0),
            progress: progress,
            direction: back
                ? PageTurnDirection.backward
                : PageTurnDirection.forward,
          );
          expect(await turning(elapsed, back: back), equals(engine));
        }
      }
    });

    for (final (name, by, settlesAt) in const [
      ('turns on', Offset(-300, 150), 1.0),
      ('falls back', Offset(-120, 100), 0.0),
    ]) {
      testWidgets('a page let go at a slant is drawn with its lean easing out '
          'as it $name', (tester) async {
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: view(
              duration: const Duration(milliseconds: 400),
              curve: Curves.linear,
              itemBuilder: marked,
            ),
          ),
        );
        final (gesture, time) = await pull(tester, nearTheRight, by);
        await gesture.up(timeStamp: time + atRest);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 40));
        final settling = await pixelsOf(tester, key);

        // Forty milliseconds after it is let go, the page is drawn as the
        // engine draws it that much further on its way with the lean eased, and
        // not as with the lean it was let go at.
        final (drag, held) = dragged(nearTheRight, by);
        // The rest of the turn takes its share of the 400 milliseconds, to the
        // microsecond, as an animation controller measures it.
        final rest =
            const Duration(milliseconds: 400) *
            (settlesAt - held.progress).abs();
        final elapsed =
            (40000 / Duration.microsecondsPerSecond) /
            (rest.inMicroseconds / Duration.microsecondsPerSecond);
        final progress = held.progress + (settlesAt - held.progress) * elapsed;
        Future<Uint8List> engineWith(double leanAngle) => engineFrame(
          tester,
          flat: markedPage(1),
          face: markedPage(0),
          progress: progress,
          fingerStart: drag.fingerStart,
          fingerAcross: drag.fingerAcross,
          leanAngle: leanAngle,
        );
        final eased = await engineWith(
          PageTurnDragProgress.settlingLean(
            leanAngle: held.leanAngle,
            releasedAt: held.progress,
            settlesAt: settlesAt,
            progress: progress,
          ),
        );
        expect(settling, equals(eased));
        expect(settling, isNot(equals(await engineWith(held.leanAngle))));
      });
    }

    testWidgets('a turn that takes over a held page draws that page from its '
        'first frame', (tester) async {
      final key = GlobalKey();
      final controller = controllerOn();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: view(controller: controller, itemBuilder: tinted),
        ),
      );
      final flat = await pixelsOf(tester, key);

      final (gesture, time) = await pull(
        tester,
        nearTheRight,
        const Offset(-100, 0),
      );
      controller.nextPage();
      await tester.pump();

      expect(await pixelsOf(tester, key), equals(flat));
      await gesture.up(timeStamp: time + atRest);
      await tester.pumpAndSettle();
    });

    testWidgets('a turn from a page not yet built draws that page from its '
        'first frame', (tester) async {
      final key = GlobalKey();
      final controller = controllerOn(3);
      Widget tintedView() => RepaintBoundary(
        key: key,
        child: view(controller: controller, itemBuilder: tinted),
      );
      await tester.pumpWidget(tintedView());
      final flat = await pixelsOf(tester, key);

      controller.jumpToPage(0);
      await tester.pump();
      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      // A turn to page 3, and at once one on from it: page 3 turns without
      // having been shown.
      controller.animateToPage(3);
      controller.nextPage();
      await tester.pump();

      expect(await pixelsOf(tester, key), equals(flat));
      await tester.pumpAndSettle();
      expect(controller.page, 4);
    });

    testWidgets('a held page is drawn from a picture as sharp as the screen, '
        'in the next frame when the screen changes', (tester) async {
      addTearDown(tester.view.reset);

      // The view's pixels, at two to a logical pixel, with a round page held
      // after the same pull, on a screen with [from] pixels to a logical
      // pixel when the pull starts and [to] once the page is held.
      Future<Uint8List> held({required double from, required double to}) async {
        void sharpness(double pixelRatio) {
          tester.view.devicePixelRatio = pixelRatio;
          tester.view.physicalSize = const Size(800, 600) * pixelRatio;
        }

        sharpness(from);
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: view(itemBuilder: round),
          ),
        );
        final (gesture, time) = await pull(
          tester,
          nearTheRight,
          const Offset(-300, 0),
        );
        sharpness(to);
        await tester.pump();
        final pixels = await pixelsOf(tester, key, pixelRatio: 2);
        await gesture.up(timeStamp: time + atRest);
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
        return pixels;
      }

      final sharp = await held(from: 2, to: 2);
      final sharpened = await held(from: 1, to: 2);
      final coarse = await held(from: 1, to: 1);

      expect(sharpened, equals(sharp));
      expect(coarse, isNot(equals(sharp)));
    });

    testWidgets('a turning page is pictured at the screen\'s pixel ratio, '
        'whatever the scale the view is shown at', (tester) async {
      final widths = <int>[];
      void track(ObjectEvent event) {
        if (event is ObjectCreated && event.object is ui.Image) {
          widths.add((event.object as ui.Image).width);
        }
      }

      FlutterMemoryAllocations.instance.addListener(track);
      addTearDown(
        () => FlutterMemoryAllocations.instance.removeListener(track),
      );
      for (final scale in [0.5, 2.0, 8.0]) {
        final controller = controllerOn();
        // Laid out 400 wide, and shown at the scale.
        await tester.pumpWidget(
          Align(
            alignment: Alignment.topLeft,
            child: Transform.scale(
              scale: scale,
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 400,
                height: 300,
                child: view(controller: controller),
              ),
            ),
          ),
        );
        widths.clear();

        controller.nextPage();
        await tester.pump();

        expect(widths, [
          (400 * tester.view.devicePixelRatio).round(),
        ], reason: 'shown at $scale');
        await tester.pumpAndSettle();
      }
    });

    testWidgets('a view shown at 8 times its size draws its turning page', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = const Size(800, 600) * 3;
      final controller = controllerOn();
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: ClipRect(
            child: Transform.scale(
              scale: 8,
              child: view(
                controller: controller,
                itemBuilder: tinted,
                curve: Curves.linear,
                style: const PageTurnStyle(shadowOpacity: 0),
              ),
            ),
          ),
        ),
      );

      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));

      // The pixels in the first page's colour, which only the turning page
      // has: the page beneath is the second.
      final pixels = await pixelsOf(tester, key, pixelRatio: 0.25);
      var turning = 0;
      for (var k = 0; k < pixels.length; k += 4) {
        if (pixels[k] == 0x20 &&
            pixels[k + 1] == 0x30 &&
            pixels[k + 2] == 0x50) {
          turning++;
        }
      }
      expect(turning, greaterThan(0));
      await tester.pumpAndSettle();
    });

    testWidgets('a view kept alive and scrolled out of sight while a page '
        'turns lets the turn run to its end', (tester) async {
      final pages = PageController();
      addTearDown(pages.dispose);
      final controller = controllerOn();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: PageView(
            controller: pages,
            children: [
              _KeptAlive(
                child: PageTurnView.builder(
                  controller: controller,
                  itemCount: 3,
                  itemBuilder: tinted,
                ),
              ),
              const SizedBox.expand(),
            ],
          ),
        ),
      );
      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      pages.jumpToPage(1);
      await tester.pump();

      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(controller.page, 1);
    });

    testWidgets('a turning page is drawn, in the next frame, from a picture '
        'of it at the size the view becomes', (tester) async {
      // The view's pixels a quarter of the way through a turn, the turning
      // page's face still showing, in a box 600 by 500. The view has that
      // size from the start, or takes it at that moment.
      Future<Uint8List> turning({required bool sizedFromStart}) async {
        final controller = controllerOn();
        final key = GlobalKey();
        Widget sized(Size size) => Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox.fromSize(
              size: size,
              child: view(
                controller: controller,
                duration: const Duration(milliseconds: 400),
                curve: Curves.linear,
                itemBuilder: round,
              ),
            ),
          ),
        );
        const big = Size(600, 500);
        await tester.pumpWidget(
          sized(sizedFromStart ? big : const Size(400, 300)),
        );
        controller.nextPage();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpWidget(sized(big));
        final pixels = await pixelsOf(tester, key);
        await tester.pumpWidget(const SizedBox());
        return pixels;
      }

      final sized = await turning(sizedFromStart: true);
      final resized = await turning(sizedFromStart: false);

      expect(resized, equals(sized));
    });

    const grey = Color(0xFF808080);
    const blue = Color(0xFF204080);

    /// A view, under [key], whose page 0 is [first] and the pages after it
    /// white, and whose turns take 400 milliseconds at an even pace.
    Widget pages(GlobalKey key, PageTurnController controller, Color first) =>
        RepaintBoundary(
          key: key,
          child: view(
            controller: controller,
            duration: const Duration(milliseconds: 400),
            curve: Curves.linear,
            itemBuilder: (context, index) =>
                ColoredBox(color: index == 0 ? first : const Color(0xFFFFFFFF)),
          ),
        );

    testWidgets('a turning page is drawn from the picture taken as its turn '
        'is first drawn, not from what the page shows later', (tester) async {
      // The view's pixels a quarter of the way through the turn from page
      // 0, its face showing, which is grey as the turn starts and blue from
      // an eighth of the way, or grey all along.
      Future<Uint8List> turning({required bool turnsBlue}) async {
        final controller = controllerOn();
        final key = GlobalKey();
        await tester.pumpWidget(pages(key, controller, grey));
        controller.nextPage();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpWidget(
          pages(key, controller, turnsBlue ? blue : grey),
        );
        await tester.pump(const Duration(milliseconds: 50));
        final pixels = await pixelsOf(tester, key);
        await tester.pumpWidget(const SizedBox());
        return pixels;
      }

      expect(
        await turning(turnsBlue: true),
        equals(await turning(turnsBlue: false)),
      );
    });

    testWidgets('a page on the sheets of two turns running is drawn from a '
        'picture taken as the second starts', (tester) async {
      // The view's pixels three quarters of the way through the turn back
      // to page 0, its face showing again, begun a quarter of the way
      // through the turn from it. Page 0 is blue from the start, or grey
      // until the turn back begins.
      Future<Uint8List> turnedBack({required bool blueFromStart}) async {
        final controller = controllerOn();
        final key = GlobalKey();
        await tester.pumpWidget(
          pages(key, controller, blueFromStart ? blue : grey),
        );
        controller.nextPage();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpWidget(pages(key, controller, blue));
        controller.previousPage();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        final pixels = await pixelsOf(tester, key);
        await tester.pumpWidget(const SizedBox());
        return pixels;
      }

      final blueAllAlong = await turnedBack(blueFromStart: true);
      final turnedBlue = await turnedBack(blueFromStart: false);

      expect(turnedBlue, equals(blueAllAlong));
    });

    testWidgets('a held page is redrawn in a style the view is given', (
      tester,
    ) async {
      const style = PageTurnStyle(shadowOpacity: 0);
      final styledFromStart = await heldPixels(
        tester,
        view(style: style),
        nearTheRight,
        const Offset(-300, 0),
      );
      final key = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(key: key, child: view()));
      final (gesture, time) = await pull(
        tester,
        nearTheRight,
        const Offset(-300, 0),
      );
      final unstyled = await pixelsOf(tester, key);

      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: view(style: style),
        ),
      );

      final restyled = await pixelsOf(tester, key);
      expect(restyled, isNot(equals(unstyled)));
      expect(restyled, equals(styledFromStart));

      await gesture.up(timeStamp: time + atRest);
      await tester.pumpAndSettle();
    });

    testWidgets('a held page\'s shadow is redrawn as soft as a blur radius the '
        'view is given makes it', (tester) async {
      const style = PageTurnStyle(shadowBlurRadius: 0);
      final styledFromStart = await heldPixels(
        tester,
        view(style: style),
        nearTheRight,
        const Offset(-300, 0),
      );
      final key = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(key: key, child: view()));
      final (gesture, time) = await pull(
        tester,
        nearTheRight,
        const Offset(-300, 0),
      );
      final unstyled = await pixelsOf(tester, key);

      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: view(style: style),
        ),
      );

      final restyled = await pixelsOf(tester, key);
      expect(restyled, isNot(equals(unstyled)));
      expect(restyled, equals(styledFromStart));

      await gesture.up(timeStamp: time + atRest);
      await tester.pumpAndSettle();
    });

    testWidgets('a turning sheet\'s plain paper, in an outline or filling '
        'its box, is redrawn in a background colour the view is given', (
      tester,
    ) async {
      // A sheet whose front is plain, and whose back is a block to the right
      // of its centre, which gives the front its outline, or is plain too.
      Widget? plain(BuildContext context, int index) => null;
      Widget block(BuildContext context, int index) => const Align(
        alignment: Alignment(0.6, 0),
        child: SizedBox(
          width: 120,
          height: 80,
          child: ColoredBox(color: Color(0xFF203050)),
        ),
      );
      for (final back in [block, plain]) {
        Widget sheets(PageTurnController controller, Color paper) =>
            Directionality(
              textDirection: TextDirection.ltr,
              child: PageTurnView.sheets(
                sheetCount: 2,
                frontBuilder: plain,
                backBuilder: back,
                controller: controller,
                duration: const Duration(milliseconds: 400),
                curve: Curves.linear,
                style: PageTurnStyle(backgroundColor: paper),
              ),
            );
        // The view 160 milliseconds into its turn on, in [paper] from 80
        // milliseconds into it, and in [from] until then.
        Future<Uint8List> turning(Color paper, {required Color from}) async {
          final controller = controllerOn();
          final key = GlobalKey();
          await tester.pumpWidget(
            RepaintBoundary(key: key, child: sheets(controller, from)),
          );
          controller.nextPage();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 80));
          await tester.pumpWidget(
            RepaintBoundary(key: key, child: sheets(controller, paper)),
          );
          await tester.pump(const Duration(milliseconds: 80));
          return pixelsOf(tester, key);
        }

        const blue = Color(0xFF80A0C0), red = Color(0xFFC04040);
        final recoloured = await turning(red, from: blue);
        expect(recoloured, isNot(equals(await turning(blue, from: blue))));
        expect(recoloured, equals(await turning(red, from: red)));
      }
    });

    testWidgets('what is around the view is not repainted as its pages '
        'turn', (tester) async {
      final painted = <int>[];
      final controller = controllerOn();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            children: [
              CustomPaint(
                painter: PaintLog(0, painted),
                child: const SizedBox(width: 800, height: 100),
              ),
              Expanded(child: view(controller: controller)),
            ],
          ),
        ),
      );
      painted.clear();

      controller.nextPage();
      await tester.pumpAndSettle();

      expect(controller.page, 1);
      expect(painted, isEmpty);
    });

    testWidgets('a picture of a page draws what follows a layer link in it '
        'where the link puts it', (tester) async {
      final link = LayerLink();
      final controller = controllerOn();
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: view(
            controller: controller,
            itemBuilder: (context, index) => ColoredBox(
              color: const Color(0xFFFFFFFF),
              child: index != 0
                  ? null
                  : Stack(
                      children: [
                        Positioned(
                          left: 100,
                          top: 100,
                          width: 50,
                          height: 50,
                          child: CompositedTransformTarget(link: link),
                        ),
                        Positioned(
                          left: 0,
                          top: 0,
                          width: 50,
                          height: 50,
                          child: CompositedTransformFollower(
                            link: link,
                            offset: const Offset(0, 80),
                            child: const ColoredBox(color: Color(0xFF204080)),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      );

      // A turn's first frame draws its page as it lay: the follower 80 below
      // its target, and not at the page's top left, where it lies unlinked.
      controller.nextPage();
      await tester.pump();

      final pixels = await pixelsOf(tester, key);
      List<int> at(int x, int y) =>
          pixels.sublist((y * 800 + x) * 4, (y * 800 + x + 1) * 4);
      const follower = [0x20, 0x40, 0x80, 0xFF];
      expect(at(125, 205), follower);
      expect(at(25, 25), isNot(follower));
    });

    testWidgets('the pages that lie flat are not repainted as the sheet '
        'turns', (tester) async {
      final painted = <int>[];
      final controller = controllerOn();
      await tester.pumpWidget(
        view(
          itemCount: 6,
          controller: controller,
          layout: const PageTurnLayout.book(),
          itemBuilder: (context, index) => CustomPaint(
            painter: PaintLog(index, painted),
            child: const SizedBox.expand(),
          ),
        ),
      );

      // Pages 1 and 2 are on the sheet; pages 0 and 3 lie flat.
      controller.nextPage();
      await tester.pump();
      painted.clear();
      for (var frame = 0; frame < 10; frame++) {
        await tester.pump(const Duration(milliseconds: 40));
      }

      expect(painted, isEmpty);
    });

    testWidgets('the pages on the turning sheet are said not to be painted '
        'where they lie', (tester) async {
      // Whether every render object above the page at [index] says it
      // paints its child, as an ink splash on a Material above would ask.
      bool isPainted(int index) {
        RenderObject child = tester.renderObject(page(index));
        for (
          var parent = child.parent;
          parent != null;
          parent = parent.parent
        ) {
          if (!parent.paintsChild(child)) return false;
          child = parent;
        }
        return true;
      }

      final controller = controllerOn();
      await tester.pumpWidget(
        view(
          controller: controller,
          layout: const PageTurnLayout.book(),
          itemCount: 6,
        ),
      );
      expect([isPainted(0), isPainted(1)], [true, true]);

      // The sheet that turns from pages 0 and 1 has page 1 on its face and
      // page 2 on its back.
      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        [for (var index = 0; index < 4; index++) isPainted(index)],
        [true, false, false, true],
      );

      await tester.pumpAndSettle();
      expect([isPainted(2), isPainted(3)], [true, true]);
    });

    testWidgets('a view that has turned a page and gone has disposed of '
        'its animation and its layers', (tester) async {
      final left = <Object>{};
      void track(ObjectEvent event) {
        final object = event.object;
        if (object is! AnimationController && object is! OffsetLayer) return;
        if (event is ObjectCreated) left.add(object);
        if (event is ObjectDisposed) left.remove(object);
      }

      await tester.pumpWidget(const SizedBox());
      FlutterMemoryAllocations.instance.addListener(track);
      addTearDown(
        () => FlutterMemoryAllocations.instance.removeListener(track),
      );
      final controller = controllerOn();
      await tester.pumpWidget(
        view(controller: controller, itemBuilder: tinted),
      );
      controller.nextPage();
      await tester.pumpAndSettle();
      expect(left, isNotEmpty);

      await tester.pumpWidget(const SizedBox());

      expect(left, isEmpty);
    });

    testWidgets('a turn holds two pictures at most, and none once it has '
        'ended, however it ends', (tester) async {
      final (:held, :most) = trackPictures();
      addTearDown(tester.view.reset);
      final controller = controllerOn();
      // A book whose page 4, the back of the sheet that turns from pages 2
      // and 3, holds a platform view.
      Widget book({
        Size size = const Size(600, 400),
        PageTurnEdge? edge,
        int itemCount = 8,
      }) => Center(
        child: SizedBox.fromSize(
          size: size,
          child: view(
            itemCount: itemCount,
            controller: controller,
            edge: edge,
            layout: const PageTurnLayout.book(),
            itemBuilder: (context, index) => index == 4
                ? const PlatformViewStandIn()
                : tinted(context, index),
          ),
        ),
      );
      Future<void> turnPartWay() async {
        controller.nextPage();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
      }

      await tester.pumpWidget(book());

      // A turn that runs to its end.
      await turnPartWay();
      expect(held(), 2);
      await tester.pumpAndSettle();
      expect(held(), 0);

      // A turn that cannot take the picture of its back page, dropped by a
      // jump.
      await turnPartWay();
      expect(tester.takeException(), isFlutterError);
      expect(held(), 1);
      controller.jumpToPage(0);
      await tester.pump();
      expect(held(), 0);

      // A turn another takes over.
      await turnPartWay();
      controller.jumpToPage(6);
      controller.previousPage();
      await tester.pump();
      expect(held(), 2);
      controller.jumpToPage(0);
      await tester.pump();
      expect(held(), 0);

      // A turn whose pictures are taken again, at a new size and at a new
      // sharpness, dropped by a change of hinge.
      await turnPartWay();
      await tester.pumpWidget(book(size: const Size(500, 300)));
      expect(held(), 2);
      tester.view.devicePixelRatio = 2;
      await tester.pump();
      expect(held(), 2);
      await tester.pumpWidget(
        book(size: const Size(500, 300), edge: PageTurnEdge.top),
      );
      expect(held(), 0);

      // A turn that loses its pages.
      await turnPartWay();
      expect(held(), 2);
      await tester.pumpWidget(book(itemCount: 1));
      expect(held(), 0);

      // A turn still in progress when the view goes.
      await tester.pumpWidget(book());
      await turnPartWay();
      expect(held(), 2);
      await tester.pumpWidget(const SizedBox());
      expect(held(), 0);
      expect(most(), 2);
    });

    testWidgets('reports one error, naming the page, for the turn of a page '
        'that holds a platform view, however the view changes as it turns', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      final namesThePage = isFlutterError.having(
        (error) => error.message,
        'message',
        startsWith('Page 0 of a PageTurnView holds a platform view'),
      );
      final controller = controllerOn();
      Widget sized(double width) => Center(
        child: SizedBox(
          width: width,
          height: 600,
          child: view(
            controller: controller,
            itemBuilder: (context, index) => const PlatformViewStandIn(),
          ),
        ),
      );
      await tester.pumpWidget(sized(800));
      expect(tester.takeException(), isNull);

      controller.nextPage();
      await tester.pump();
      expect(tester.takeException(), namesThePage);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(sized(700));
      tester.view.devicePixelRatio = 2;
      await tester.pump();
      expect(tester.takeException(), isNull);

      controller.jumpToPage(1);
      await tester.pump();
    });

    testWidgets('reports one error for a turn whose pictures cannot be taken, '
        'whatever the failure, and lets the turn run undrawn', (tester) async {
      // A screen of no pixels gives a picture of none, which the engine
      // cannot make. The sheet has a page on each side.
      final controller = controllerOn();
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(800, 600), devicePixelRatio: 0),
          child: view(
            controller: controller,
            itemCount: 6,
            layout: const PageTurnLayout.book(),
          ),
        ),
      );

      controller.nextPage();
      await tester.pump();
      // The failure, of whatever kind the platform gives, reported once: more
      // than one would be taken as a message saying how many there were.
      expect(tester.takeException(), allOf(isNotNull, isNot(isA<String>())));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(controller.page, 2);
    });

    testWidgets('after the turn of a page that holds a platform view, draws '
        'the turns of the pages that hold none', (tester) async {
      // The view's pixels 100 milliseconds into the turn from page 1: of a
      // view opened on page 1, or of one that has first begun the turn of a
      // page 0 that holds a platform view.
      Future<Uint8List> turning({required bool afterPlatformView}) async {
        final controller = controllerOn(afterPlatformView ? 0 : 1);
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: view(
              controller: controller,
              itemBuilder: (context, index) => afterPlatformView && index == 0
                  ? const PlatformViewStandIn()
                  : tinted(context, index),
            ),
          ),
        );
        if (afterPlatformView) {
          controller.nextPage();
          await tester.pump();
          expect(tester.takeException(), isFlutterError);
          controller.jumpToPage(1);
          await tester.pump();
        }
        controller.nextPage();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        final pixels = await pixelsOf(tester, key);
        await tester.pumpWidget(const SizedBox());
        return pixels;
      }

      final opened = await turning(afterPlatformView: false);
      final after = await turning(afterPlatformView: true);

      expect(after, equals(opened));
    });
  });
}

/// [child], kept alive in a list while scrolled out of sight.
class _KeptAlive extends StatefulWidget {
  const _KeptAlive({required this.child});

  final Widget child;

  @override
  State<_KeptAlive> createState() => _KeptAliveState();
}

class _KeptAliveState extends State<_KeptAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
