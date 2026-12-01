import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:page_turn_animation/page_turn_animation.dart';

import 'page_turn_view_harness.dart';

void main() {
  useViewHarness();

  group('the book layout', () {
    // The test view is 800 by 600. Over a left or right hinge its spine runs
    // down the middle and each page is 400 long; over a top or bottom hinge
    // it runs across the middle and each page is 300 long.
    const book = PageTurnLayout.book();
    const withCover = PageTurnLayout.book(cover: true);

    testWidgets('shows the first two pages facing each other', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(
        view(controller: controller, layout: book, preloadPages: 0),
      );

      Rect boxOf(int index) => tester.getRect(
        find.ancestor(of: page(index), matching: find.byType(TestPage)),
      );
      expect(boxOf(0), const Rect.fromLTWH(0, 0, 400, 600));
      expect(boxOf(1), const Rect.fromLTWH(400, 0, 400, 600));
      expect(tester.getCenter(page(0)), const Offset(200, 300));
      expect(tester.getCenter(page(1)), const Offset(600, 300));
      expect(created, unorderedEquals([0, 1]));
      expect(controller.page, 0);
    });

    testWidgets('the facing pages change sides when the hinge does', (
      tester,
    ) async {
      await tester.pumpWidget(view(layout: book));
      expect(tester.getCenter(page(0)), const Offset(200, 300));

      await tester.pumpWidget(view(layout: book, edge: PageTurnEdge.right));

      expect(tester.getCenter(page(0)), const Offset(600, 300));
      expect(tester.getCenter(page(1)), const Offset(200, 300));
    });

    testWidgets('the last of an odd number of pages stands alone', (
      tester,
    ) async {
      final controller = controllerOn(2);
      await tester.pumpWidget(
        view(
          itemCount: 3,
          controller: controller,
          layout: book,
          preloadPages: 0,
        ),
      );

      expect(tester.getCenter(page(2)), const Offset(200, 300));
      expect(created, [2]);
      expect(controller.page, 2);
    });

    testWidgets('a page that stands alone at the end is turned to and from '
        'as one sheet', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(
        view(itemCount: 3, controller: controller, layout: book),
      );

      // Page 1 turns over the spine with page 2 on its back.
      controller.nextPage();
      await tester.pumpAndSettle();
      expect(tester.getCenter(page(2)), const Offset(200, 300));
      expect(page(0), findsNothing);
      expect(page(1), findsNothing);
      expect(controller.page, 2);
      expect(controller.hasNextPage, isFalse);

      await pullAndLetGo(tester, const Offset(100, 300), const Offset(350, 0));
      expect(tester.getCenter(page(0)), const Offset(200, 300));
      expect(tester.getCenter(page(1)), const Offset(600, 300));
      expect(changed, [2, 0]);
    });

    testWidgets('a tap on the empty side beside the cover reaches what lies '
        'behind the view', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
              ),
              view(layout: withCover),
            ],
          ),
        ),
      );

      // The cover lies on the right, and its page takes the taps on it.
      await tester.tapAt(const Offset(600, 300));
      expect(taps, 0);
      await tester.tapAt(const Offset(200, 300));
      expect(taps, 1);
    });

    testWidgets('a drag from the empty side beside the cover turns the '
        'cover', (tester) async {
      await tester.pumpWidget(view(layout: withCover));

      await pullAndLetGo(tester, const Offset(300, 300), const Offset(-250, 0));

      expect(page(1), findsOneWidget);
      expect(page(2), findsOneWidget);
      expect(changed, [1]);
    });

    testWidgets('with a cover, the first page stands alone on the side that '
        'turns to the next', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(
        view(controller: controller, layout: withCover, preloadPages: 0),
      );

      expect(tester.getCenter(page(0)), const Offset(600, 300));
      expect(created, [0]);

      controller.nextPage();
      await tester.pumpAndSettle();
      expect(tester.getCenter(page(1)), const Offset(200, 300));
      expect(tester.getCenter(page(2)), const Offset(600, 300));
      expect(page(0), findsNothing);
      expect(controller.page, 1);
      expect(changed, [1]);

      controller.previousPage();
      await tester.pumpAndSettle();
      expect(page(0), findsOneWidget);
      expect(page(1), findsNothing);
      expect(changed, [1, 0]);
    });

    testWidgets('starts where the controller\'s page is shown, and makes the '
        'lowest page shown the controller\'s', (tester) async {
      final controller = controllerOn(3);
      var told = 0;
      controller.addListener(() => told++);
      await tester.pumpWidget(view(controller: controller, layout: book));

      expect(page(2), findsOneWidget);
      expect(page(3), findsOneWidget);
      expect(controller.page, 2);
      expect(told, 1);
      expect(changed, isEmpty);
    });

    testWidgets('nextPage and previousPage turn one sheet', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(
        view(itemCount: 6, controller: controller, layout: book),
      );

      controller.nextPage();
      await tester.pump();
      // Through the turn the pages of both places are built.
      expect(created, unorderedEquals([0, 1, 2, 3]));
      await tester.pumpAndSettle();
      expect(page(2), findsOneWidget);
      expect(page(3), findsOneWidget);
      expect(page(1), findsNothing);
      expect(controller.page, 2);

      controller.previousPage();
      await tester.pumpAndSettle();
      expect(page(0), findsOneWidget);
      expect(page(1), findsOneWidget);
      expect(changed, [2, 0]);
    });

    testWidgets('turns nothing past the first and last pages', (tester) async {
      final controller = controllerOn(4);
      await tester.pumpWidget(
        view(itemCount: 6, controller: controller, layout: book),
      );

      await expectNoTurn(tester, controller.nextPage);
      controller.jumpToPage(0);
      await expectNoTurn(tester, controller.previousPage);
      await tester.pump();

      expect(controller.page, 0);
      expect(changed, [0]);
    });

    testWidgets('animateToPage and jumpToPage go to where a page is shown', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(
        view(itemCount: 6, controller: controller, layout: book),
      );

      controller.animateToPage(5);
      await tester.pumpAndSettle();
      expect(page(4), findsOneWidget);
      expect(page(5), findsOneWidget);
      expect(controller.page, 4);

      controller.jumpToPage(3);
      await tester.pump();
      expect(page(2), findsOneWidget);
      expect(page(3), findsOneWidget);
      expect(controller.page, 2);
      expect(changed, [4, 2]);
    });

    testWidgets('animateToPage to a page that is shown turns nothing', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(
        view(controller: controller, layout: book, preloadPages: 0),
      );

      await expectNoTurn(tester, () => controller.animateToPage(1));
      await tester.pump();

      expect(created, unorderedEquals([0, 1]));
      expect(changed, isEmpty);
    });

    testWidgets('pages keep their state through a turn', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(
        view(itemCount: 6, controller: controller, layout: book),
      );

      controller.nextPage();
      await tester.pump();
      final left = tester.state(find.widgetWithText(TestPage, 'Page 2'));
      final right = tester.state(find.widgetWithText(TestPage, 'Page 3'));
      await tester.pumpAndSettle();

      expect(tester.state(find.widgetWithText(TestPage, 'Page 2')), same(left));
      expect(
        tester.state(find.widgetWithText(TestPage, 'Page 3')),
        same(right),
      );
    });

    testWidgets('preloaded pages are the facing pairs beside the pages '
        'shown', (tester) async {
      final controller = controllerOn(2);
      await tester.pumpWidget(
        view(
          itemCount: 8,
          controller: controller,
          layout: book,
          preloadPages: 1,
        ),
      );

      expect(created, unorderedEquals([0, 1, 2, 3, 4, 5]));
      for (final index in [0, 1, 4, 5]) {
        expect(page(index), findsNothing);
        expect(page(index, outOfSight: true), findsOneWidget);
      }
    });

    testWidgets('a turn\'s first frame draws the pages as they lay', (
      tester,
    ) async {
      final key = GlobalKey();
      final controller = controllerOn();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: view(
            itemCount: 6,
            controller: controller,
            layout: book,
            itemBuilder: tinted,
          ),
        ),
      );
      final flat = await pixelsOf(tester, key);

      controller.nextPage();
      await tester.pump();

      expect(await pixelsOf(tester, key), equals(flat));
      await tester.pumpAndSettle();
    });

    testWidgets('a sheet that turns on is drawn as the engine draws it, '
        'with the next page on its back', (tester) async {
      final controller = controllerOn();
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: view(
            itemCount: 6,
            controller: controller,
            layout: book,
            duration: const Duration(milliseconds: 400),
            curve: Curves.linear,
            itemBuilder: marked,
          ),
        ),
      );

      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 240));
      final turning = await pixelsOf(tester, key);

      // From pages 0 and 1 to pages 2 and 3: pages 0 and 3 lie flat, and the
      // sheet is page 1 with page 2 on its back, in page 1's box.
      final engine = await engineFrame(
        tester,
        flat: Row(
          children: [
            Expanded(child: markedPage(0)),
            Expanded(child: markedPage(3)),
          ],
        ),
        face: markedPage(1),
        back: markedPage(2),
        box: const Rect.fromLTWH(400, 0, 400, 600),
        progress: 0.6,
        completionAngle: PageTurnInputs.minCompletionAngle,
      );
      expect(turning, equals(engine));
    });

    group('a turn back that runs on its own', () {
      const turnedOver = PageTurnLayout.book(
        backTurn: PageTurnBackTurn.turnedOver,
      );

      /// The view's pixels a quarter of the way through a turn of a second
      /// at an even pace, from the pages [from] is shown with: on to the
      /// next, or [back] to those before, with [layout].
      Future<Uint8List> turning(
        WidgetTester tester, {
        required int from,
        required bool back,
        PageTurnLayout layout = book,
        Duration into = const Duration(milliseconds: 250),
      }) async {
        final key = GlobalKey();
        final controller = controllerOn(from);
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: view(
              itemCount: 6,
              controller: controller,
              layout: layout,
              duration: const Duration(seconds: 1),
              curve: Curves.linear,
              itemBuilder: tinted,
            ),
          ),
        );
        back ? controller.previousPage() : controller.nextPage();
        await tester.pump();
        await tester.pump(into);
        final pixels = await pixelsOf(tester, key);
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
        return pixels;
      }

      testWidgets('is the forward turn played backward', (tester) async {
        final forward = await turning(tester, from: 0, back: false);
        final back = await turning(
          tester,
          from: 2,
          back: true,
          into: const Duration(milliseconds: 750),
        );

        expect(back, equals(forward));
      });

      testWidgets('with turnedOver, turns the facing page over the spine as '
          'a drag back does', (tester) async {
        final back = await turning(
          tester,
          from: 2,
          back: true,
          layout: turnedOver,
        );
        final reversed = await turning(tester, from: 2, back: true);
        // A drag back a quarter of the way through the drag box, 0.7 of the
        // page's 400: 70 past its acceptance.
        final controller = controllerOn(2);
        final dragged = await heldPixels(
          tester,
          view(
            itemCount: 6,
            controller: controller,
            layout: book,
            itemBuilder: tinted,
          ),
          const Offset(500, 300),
          const Offset(70, 0),
        );

        expect(back, equals(dragged));
        expect(back, isNot(equals(reversed)));
      });

      for (final (name, layout, over) in [
        ('played backward', book, false),
        ('turned over', turnedOver, true),
      ]) {
        testWidgets('$name, is drawn as the engine draws its sheet', (
          tester,
        ) async {
          final controller = controllerOn(2);
          final key = GlobalKey();
          await tester.pumpWidget(
            RepaintBoundary(
              key: key,
              child: view(
                itemCount: 6,
                controller: controller,
                layout: layout,
                duration: const Duration(milliseconds: 400),
                curve: Curves.linear,
                itemBuilder: marked,
              ),
            ),
          );

          controller.previousPage();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 160));
          final turning = await pixelsOf(tester, key);

          // From pages 2 and 3 back to pages 0 and 1: pages 0 and 3 lie
          // flat. Played backward, the sheet is the one that turned on, page
          // 1 with page 2 on its back, in page 1's box. Turned over, it is
          // page 2 with page 1 on its back, in page 2's box, over the edge
          // the other side of it.
          final engine = await engineFrame(
            tester,
            flat: Row(
              children: [
                Expanded(child: markedPage(0)),
                Expanded(child: markedPage(3)),
              ],
            ),
            face: markedPage(over ? 2 : 1),
            back: markedPage(over ? 1 : 2),
            box: over
                ? const Rect.fromLTWH(0, 0, 400, 600)
                : const Rect.fromLTWH(400, 0, 400, 600),
            progress: 0.4,
            direction: over
                ? PageTurnDirection.forward
                : PageTurnDirection.backward,
            edge: over ? PageTurnEdge.right : PageTurnEdge.left,
            completionAngle: PageTurnInputs.minCompletionAngle,
          );
          expect(turning, equals(engine));
        });

        testWidgets('$name, starts with the pages drawn as they lay', (
          tester,
        ) async {
          final key = GlobalKey();
          final controller = controllerOn(2);
          await tester.pumpWidget(
            RepaintBoundary(
              key: key,
              child: view(
                itemCount: 6,
                controller: controller,
                layout: layout,
                itemBuilder: tinted,
              ),
            ),
          );
          final flat = await pixelsOf(tester, key);

          controller.previousPage();
          await tester.pump();

          expect(await pixelsOf(tester, key), equals(flat));
          await tester.pumpAndSettle();
          expect(controller.page, 0);
        });
      }
    });

    // Accepted 300 from the spine on the page it turns, a drag holds the
    // paper there: at the standard progress threshold of 0.3 the page turns
    // on once the finger has come 90 from there. Through the drag box, 0.7 of
    // the page's 400, it turns on once the finger has come 84 from where the
    // drag is accepted.

    testWidgets('a drag forward on the page that turns to the next holds it', (
      tester,
    ) async {
      await tester.pumpWidget(view(itemCount: 6, layout: book));

      await pullAndLetGo(tester, nearTheRight, const Offset(-70, 0));
      expect(page(0), findsOneWidget);

      await pullAndLetGo(tester, nearTheRight, const Offset(-95, 0));
      expect(page(2), findsOneWidget);
      expect(page(3), findsOneWidget);
      expect(changed, [2]);
    });

    testWidgets('a drag back on the facing page holds it', (tester) async {
      final controller = controllerOn(2);
      await tester.pumpWidget(
        view(itemCount: 6, controller: controller, layout: book),
      );

      await pullAndLetGo(tester, nearTheLeft, const Offset(70, 0));
      expect(page(2), findsOneWidget);

      await pullAndLetGo(tester, nearTheLeft, const Offset(95, 0));
      expect(page(0), findsOneWidget);
      expect(page(1), findsOneWidget);
      expect(changed, [0]);
    });

    testWidgets('a drag back on the page that turns to the next goes through '
        'the drag box', (tester) async {
      final controller = controllerOn(2);
      await tester.pumpWidget(
        view(itemCount: 6, controller: controller, layout: book),
      );

      await pullAndLetGo(tester, const Offset(500, 300), const Offset(60, 0));
      expect(page(2), findsOneWidget);

      await pullAndLetGo(tester, const Offset(500, 300), const Offset(90, 0));
      expect(page(0), findsOneWidget);
      expect(changed, [0]);
    });

    testWidgets('a drag forward on the facing page goes through the drag box', (
      tester,
    ) async {
      await tester.pumpWidget(view(itemCount: 6, layout: book));

      await pullAndLetGo(tester, const Offset(300, 300), const Offset(-60, 0));
      expect(page(0), findsOneWidget);

      await pullAndLetGo(tester, const Offset(300, 300), const Offset(-90, 0));
      expect(page(2), findsOneWidget);
      expect(changed, [2]);
    });

    testWidgets('a drag holds the paper where the view accepts it, which '
        'stays under the finger', (tester) async {
      // The view's pixels, held after a pull, with a dark band down the
      // right-hand pages from 290 to 310 from the spine: where the view
      // accepts the drag.
      final pixels = await heldPixels(
        tester,
        view(
          itemCount: 6,
          layout: book,
          itemBuilder: (context, index) => const ColoredBox(
            color: Color(0xFFFFFFFF),
            child: Padding(
              padding: EdgeInsets.only(left: 290, right: 90),
              child: ColoredBox(color: Color(0xFF000000)),
            ),
          ),
        ),
        nearTheRight,
        const Offset(-200, 0),
      );

      // The red of the pixels under the finger, 100 from the spine, and 30
      // to either side of it, in the view's 800 by 600 pixels of red, green,
      // blue and alpha.
      int redAt(int x) => pixels[(300 * 800 + x) * 4];
      expect(redAt(500), lessThan(80));
      expect(redAt(470), greaterThan(160));
      expect(redAt(530), greaterThan(160));
    });

    testWidgets('a flick is as fast as the drag\'s flick speed for the '
        'length of one page', (tester) async {
      // 3 page lengths a second is 1200 a second: a short drag let go slower
      // than that falls back, and one let go faster turns on.
      await tester.pumpWidget(
        view(
          itemCount: 6,
          layout: book,
          drag: const PageTurnDrag(flickSpeed: 3),
        ),
      );

      await tester.flingFrom(nearTheRight, const Offset(-50, 0), 1000);
      await tester.pumpAndSettle();
      expect(page(0), findsOneWidget);

      await tester.flingFrom(nearTheRight, const Offset(-50, 0), 1800);
      await tester.pumpAndSettle();
      expect(page(2), findsOneWidget);
      expect(changed, [2]);
    });

    testWidgets('right to left, a drag toward the right goes forward', (
      tester,
    ) async {
      await tester.pumpWidget(
        view(itemCount: 6, layout: book, textDirection: TextDirection.rtl),
      );

      await pullAndLetGo(tester, nearTheLeft, const Offset(95, 0));

      expect(page(2), findsOneWidget);
      expect(changed, [2]);
    });

    for (final (name, edge, forward) in const [
      (
        'over a top hinge, a drag up goes forward and a drag down back',
        PageTurnEdge.top,
        Offset(0, -1),
      ),
      (
        'over a bottom hinge, a drag down goes forward and a drag up back',
        PageTurnEdge.bottom,
        Offset(0, 1),
      ),
    ]) {
      testWidgets(name, (tester) async {
        await tester.pumpWidget(view(itemCount: 6, layout: book, edge: edge));

        // Accepted 200 from the spine, the page turns on once the finger has
        // come 60 from there.
        await pullAndLetGo(
          tester,
          middle - forward * 200,
          forward * 70,
          claim: forward * 20,
        );
        expect(page(2), findsOneWidget);

        await pullAndLetGo(
          tester,
          middle + forward * 200,
          forward * -70,
          claim: forward * -20,
        );
        expect(page(0), findsOneWidget);
        expect(changed, [2, 0]);
      });
    }

    testWidgets('maxTurnTo is asked about the lowest page a turn would show', (
      tester,
    ) async {
      final asked = <int>[];
      await tester.pumpWidget(
        view(
          itemCount: 6,
          layout: book,
          maxTurnTo: (page) {
            asked.add(page);
            return 1;
          },
        ),
      );

      await pullAndLetGo(tester, nearTheRight, const Offset(-200, 0));
      await pullAndLetGo(tester, nearTheLeft, const Offset(200, 0));

      // Pages pair up from the first, so the lowest of each pair is even.
      expect(asked, isNotEmpty);
      expect(asked, everyElement(predicate<int>((page) => page.isEven)));
      expect(changed, [2, 0]);
    });

    testWidgets('a screen reader\'s scroll actions turn one sheet', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(
        view(itemCount: 6, controller: controller, layout: book),
      );
      expect(offering(SemanticsAction.scrollRight), findsNothing);

      tester.semantics.scrollLeft(
        scrollable: offering(SemanticsAction.scrollLeft),
      );
      await tester.pumpAndSettle();
      expect(controller.page, 2);

      tester.semantics.scrollRight(
        scrollable: offering(SemanticsAction.scrollRight),
      );
      await tester.pumpAndSettle();
      expect(controller.page, 0);
    });

    testWidgets('a page lost beside the page shown leaves that page alone', (
      tester,
    ) async {
      final controller = controllerOn(4);
      await tester.pumpWidget(
        view(itemCount: 6, controller: controller, layout: book),
      );

      await tester.pumpWidget(
        view(itemCount: 5, controller: controller, layout: book),
      );
      expect(page(4), findsOneWidget);
      expect(page(5), findsNothing);
      expect(controller.page, 4);
      expect(changed, isEmpty);

      await tester.pumpWidget(
        view(itemCount: 4, controller: controller, layout: book),
      );
      await tester.pump();
      expect(page(2), findsOneWidget);
      expect(page(3), findsOneWidget);
      expect(controller.page, 2);
      expect(changed, [2]);
    });

    testWidgets('a page added during a turn is shown at once, under the '
        'turning sheet', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(
        view(controller: controller, itemCount: 3, layout: book),
      );
      // From pages 0 and 1 to page 2, which stands alone on the left.
      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Page 3 comes to face page 2, on the right under the turning sheet.
      await tester.pumpWidget(
        view(controller: controller, itemCount: 4, layout: book),
      );
      expect(page(3), findsOneWidget);
      await tester.pumpAndSettle();
      expect(page(3), findsOneWidget);
    });

    testWidgets('a turn that shows a page the view loses is dropped', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(
        view(itemCount: 6, controller: controller, layout: book),
      );
      var ended = false;
      controller.nextPage().then((_) => ended = true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // The turn shows pages 0 to 3.
      await tester.pumpWidget(
        view(itemCount: 3, controller: controller, layout: book),
      );

      // Dropped, not left to fall back: nothing runs on.
      expect(tester.hasRunningAnimations, isFalse);
      expect(ended, isTrue);
      expect(page(0), findsOneWidget);
      expect(page(2), findsNothing);
      expect(controller.page, 0);
      expect(changed, isEmpty);
    });
  });

  group('the layout', () {
    testWidgets('changed to the book and back, shows the page the reader was '
        'on', (tester) async {
      final controller = controllerOn(3);
      Widget laidOut(PageTurnLayout layout) =>
          view(itemCount: 6, controller: controller, layout: layout);
      await tester.pumpWidget(laidOut(const PageTurnLayout.single()));

      await tester.pumpWidget(laidOut(const PageTurnLayout.book()));
      expect(controller.page, 2);
      await tester.pumpWidget(laidOut(const PageTurnLayout.single()));
      expect(controller.page, 3);

      // A turn in the book lands the reader on the lowest page it shows.
      await tester.pumpWidget(laidOut(const PageTurnLayout.book()));
      controller.nextPage();
      await tester.pumpAndSettle();
      await tester.pumpWidget(laidOut(const PageTurnLayout.single()));
      await tester.pump();
      expect(controller.page, 4);
      expect(changed, [2, 3, 2, 4]);
    });

    testWidgets('of a new view built with the controller, shows the page the '
        'reader was on', (tester) async {
      final controller = controllerOn(3);
      // A key for each layout builds a new view for each, as an app that
      // builds one for each orientation of the screen does.
      Widget newView(PageTurnLayout layout) => KeyedSubtree(
        key: ValueKey(layout),
        child: view(itemCount: 6, controller: controller, layout: layout),
      );
      await tester.pumpWidget(newView(const PageTurnLayout.single()));

      await tester.pumpWidget(newView(const PageTurnLayout.book()));
      expect(controller.page, 2);
      await tester.pumpWidget(newView(const PageTurnLayout.single()));
      expect(page(3), findsOneWidget);

      // Page 5, asked for where the book already shows it beside page 4, so
      // that no page turns.
      controller.nextPage();
      await tester.pumpAndSettle();
      await tester.pumpWidget(newView(const PageTurnLayout.book()));
      controller.animateToPage(5);
      await tester.pumpWidget(newView(const PageTurnLayout.single()));
      expect(page(5), findsOneWidget);
    });

    testWidgets('of a new view that lacks the reader\'s page, shows the '
        'controller\'s page', (tester) async {
      final controller = controllerOn(3);
      await tester.pumpWidget(
        view(
          itemCount: 4,
          controller: controller,
          layout: const PageTurnLayout.book(),
        ),
      );
      expect(controller.page, 2);

      await tester.pumpWidget(
        KeyedSubtree(
          key: const ValueKey('new'),
          child: view(itemCount: 3, controller: controller),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(controller.page, 2);
      expect(page(2), findsOneWidget);
    });

    testWidgets('changed to a single page after animateToPage, shows the page '
        'it was asked for, turned to or already shown', (tester) async {
      // From the first pages, a turn to page 5; from pages 4 and 5, none.
      for (final from in [0, 4]) {
        final controller = controllerOn(from);
        Widget laidOut(PageTurnLayout layout) =>
            view(itemCount: 6, controller: controller, layout: layout);
        await tester.pumpWidget(laidOut(const PageTurnLayout.book()));

        // Page 5 faces page 4.
        controller.animateToPage(5);
        await tester.pumpAndSettle();
        expect(controller.page, 4, reason: 'from $from');
        await tester.pumpWidget(laidOut(const PageTurnLayout.single()));

        expect(controller.page, 5, reason: 'from $from');
        expect(page(5), findsOneWidget, reason: 'from $from');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('keeps the reader on a page the view has: one whose page is '
        'lost is on the last, even once the page is back', (tester) async {
      final controller = controllerOn();
      Widget laidOut(PageTurnLayout layout, int itemCount) =>
          view(itemCount: itemCount, controller: controller, layout: layout);
      await tester.pumpWidget(laidOut(const PageTurnLayout.book(), 6));
      controller.jumpToPage(5);
      await tester.pump();

      await tester.pumpWidget(laidOut(const PageTurnLayout.book(), 5));
      await tester.pumpWidget(laidOut(const PageTurnLayout.book(), 6));
      await tester.pumpWidget(laidOut(const PageTurnLayout.single(), 6));

      expect(controller.page, 4);
      expect(page(4), findsOneWidget);
    });

    testWidgets('changed to the book, keeps the page shown beside the page it '
        'faces', (tester) async {
      final controller = controllerOn(3);
      await tester.pumpWidget(view(itemCount: 6, controller: controller));
      final shown = tester.state(find.byType(TestPage));

      await tester.pumpWidget(
        view(
          itemCount: 6,
          controller: controller,
          layout: const PageTurnLayout.book(),
        ),
      );
      await tester.pump();

      expect(page(2), findsOneWidget);
      expect(
        tester.state(find.widgetWithText(TestPage, 'Page 3')),
        same(shown),
      );
      expect(controller.page, 2);
      expect(changed, [2]);
    });

    testWidgets('changed to a single page, keeps the lowest page shown', (
      tester,
    ) async {
      final controller = controllerOn(2);
      await tester.pumpWidget(
        view(
          itemCount: 6,
          controller: controller,
          layout: const PageTurnLayout.book(),
        ),
      );
      final shown = tester.state(find.widgetWithText(TestPage, 'Page 2'));

      await tester.pumpWidget(view(itemCount: 6, controller: controller));
      await tester.pump();

      expect(tester.state(find.byType(TestPage)), same(shown));
      expect(tester.getCenter(page(2)), middle);
      expect(controller.page, 2);
      expect(changed, isEmpty);
    });

    testWidgets('given a cover, shows the page shown with the page it then '
        'faces', (tester) async {
      final controller = controllerOn(2);
      await tester.pumpWidget(
        view(
          itemCount: 6,
          controller: controller,
          layout: const PageTurnLayout.book(),
        ),
      );

      await tester.pumpWidget(
        view(
          itemCount: 6,
          controller: controller,
          layout: const PageTurnLayout.book(cover: true),
        ),
      );
      await tester.pump();

      expect(page(1), findsOneWidget);
      expect(page(2), findsOneWidget);
      expect(page(3), findsNothing);
      expect(controller.page, 1);
      expect(changed, [1]);
    });

    testWidgets('a turn in progress when the layout changes is dropped', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(itemCount: 6, controller: controller));
      var ended = false;
      controller.nextPage().then((_) => ended = true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.pumpWidget(
        view(
          itemCount: 6,
          controller: controller,
          layout: const PageTurnLayout.book(),
        ),
      );

      // Dropped, not left to fall back: nothing runs on.
      expect(tester.hasRunningAnimations, isFalse);
      expect(ended, isTrue);
      expect(page(0), findsOneWidget);
      expect(page(1), findsOneWidget);
      expect(controller.page, 0);
      expect(changed, isEmpty);
    });

    testWidgets('a turn goes on when the view is given an equal layout', (
      tester,
    ) async {
      final controller = controllerOn();
      // Built at run time, so that it is not the same object as another.
      const book = PageTurnLayout.book;
      await tester.pumpWidget(
        view(itemCount: 6, controller: controller, layout: book()),
      );
      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.pumpWidget(
        view(itemCount: 6, controller: controller, layout: book()),
      );
      expect(controller.page, 0);
      await tester.pumpAndSettle();

      expect(controller.page, 2);
      expect(changed, [2]);
    });

    testWidgets('given another way to draw a turn back alone, keeps the '
        'pages shown and draws the next turn back that way', (tester) async {
      final controller = controllerOn(2);
      final key = GlobalKey();
      Widget bookWith(PageTurnBackTurn backTurn) => RepaintBoundary(
        key: key,
        child: view(
          itemCount: 6,
          controller: controller,
          layout: PageTurnLayout.book(backTurn: backTurn),
          duration: const Duration(milliseconds: 400),
          curve: Curves.linear,
          itemBuilder: marked,
        ),
      );
      await tester.pumpWidget(bookWith(PageTurnBackTurn.reversed));

      await tester.pumpWidget(bookWith(PageTurnBackTurn.turnedOver));
      expect(controller.page, 2);
      expect(changed, isEmpty);

      // The turn back from pages 2 and 3 turns page 2 over the spine with
      // page 1 on its back, as the engine draws that sheet.
      controller.previousPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      final turning = await pixelsOf(tester, key);
      final engine = await engineFrame(
        tester,
        flat: Row(
          children: [
            Expanded(child: markedPage(0)),
            Expanded(child: markedPage(3)),
          ],
        ),
        face: markedPage(2),
        back: markedPage(1),
        box: const Rect.fromLTWH(0, 0, 400, 600),
        progress: 0.4,
        edge: PageTurnEdge.right,
        completionAngle: PageTurnInputs.minCompletionAngle,
      );
      expect(turning, equals(engine));
    });
  });
}
