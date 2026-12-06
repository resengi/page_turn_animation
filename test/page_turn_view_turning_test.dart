import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:page_turn_animation/page_turn_animation.dart';

import 'page_turn_view_harness.dart';

void main() {
  useViewHarness();

  group('turning from the controller', () {
    testWidgets('a page the view has not been built with is rejected, saying '
        'when it can be turned to', (tester) async {
      final controller = controllerOn();
      var itemCount = 5;
      late StateSetter rebuild;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            rebuild = setState;
            return view(controller: controller, itemCount: itemCount);
          },
        ),
      );

      rebuild(() => itemCount = 10);
      expect(
        () => controller.jumpToPage(7),
        throwsA(
          isRangeError.having(
            (error) => error.message,
            'message',
            contains('last built with 5 pages'),
          ),
        ),
      );
      await tester.pump();
      controller.jumpToPage(7);
      expect(controller.page, 7);
    });

    testWidgets('nextPage turns to the next page', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));

      var done = false;
      controller.nextPage().then((_) => done = true);
      await tester.pump();

      // Mid-turn: both pages are there, and the page has not changed.
      await tester.pump(const Duration(milliseconds: 200));
      expect(page(0), findsOneWidget);
      expect(page(1), findsOneWidget);
      expect(controller.page, 0);
      expect(changed, isEmpty);
      expect(done, isFalse);

      await tester.pumpAndSettle();
      expect(page(0), findsNothing);
      expect(page(1), findsOneWidget);
      expect(controller.page, 1);
      expect(changed, [1]);
      expect(done, isTrue);
    });

    testWidgets('previousPage turns back', (tester) async {
      final controller = controllerOn(2);
      await tester.pumpWidget(view(controller: controller));

      controller.previousPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(page(1), findsOneWidget);
      expect(page(2), findsOneWidget);

      await tester.pumpAndSettle();
      expect(page(1), findsOneWidget);
      expect(page(2), findsNothing);
      expect(controller.page, 1);
      expect(changed, [1]);
    });

    testWidgets('turns nothing past the first and last pages', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller, itemCount: 2));

      await expectNoTurn(tester, controller.previousPage);
      expect(controller.page, 0);

      controller.nextPage();
      await tester.pumpAndSettle();
      await expectNoTurn(tester, controller.nextPage);
      expect(controller.page, 1);
      expect(changed, [1]);
    });

    testWidgets('nextPage during a turn to the last page lets it run', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller, itemCount: 2));

      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await expectNoTurn(tester, controller.nextPage);

      // The turn to the last page is in progress as before.
      expect(controller.page, 0);
      await tester.pumpAndSettle();
      expect(controller.page, 1);
      expect(changed, [1]);
    });

    testWidgets('animateToPage turns straight to a far page', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(
        view(controller: controller, itemCount: 9, preloadPages: 0),
      );

      controller.animateToPage(6);
      await tester.pumpAndSettle();

      expect(page(6), findsOneWidget);
      expect(page(5), findsNothing);
      expect(controller.page, 6);
      // Of the pages in between, only the one on the last sheet turned is
      // built, for the turn: the turning paper's back, plain paper, has its
      // outline.
      expect(created, [0, 5, 6]);
      expect(changed, [6]);
    });

    testWidgets('animateToPage to the page shown turns nothing', (
      tester,
    ) async {
      final controller = controllerOn(2);
      await tester.pumpWidget(view(controller: controller, preloadPages: 0));

      await expectNoTurn(tester, () => controller.animateToPage(2));
      await tester.pump();

      expect(page(2), findsOneWidget);
      expect(created, [2]);
      expect(changed, isEmpty);
    });

    testWidgets('rejects a page the view does not have', (tester) async {
      final controller = controllerOn(2);
      await tester.pumpWidget(view(controller: controller));

      expect(() => controller.animateToPage(5), throwsRangeError);
      expect(() => controller.animateToPage(-1), throwsRangeError);
      expect(() => controller.jumpToPage(5), throwsRangeError);
      expect(() => controller.jumpToPage(-1), throwsRangeError);
      await tester.pump();

      expect(page(2), findsOneWidget);
      expect(controller.page, 2);
      expect(changed, isEmpty);
    });

    testWidgets('jumpToPage shows a page with no turn', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));

      controller.jumpToPage(2);
      await tester.pump();

      expect(page(2), findsOneWidget);
      expect(page(0), findsNothing);
      expect(controller.page, 2);
      expect(changed, [2]);
    });

    testWidgets('a second turn ends the first at once and goes on from it', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));

      var firstDone = false;
      controller.nextPage().then((_) => firstDone = true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      controller.nextPage();
      await tester.pump();
      expect(controller.page, 1);
      expect(firstDone, isTrue);
      expect(changed, [1]);

      await tester.pumpAndSettle();
      expect(page(2), findsOneWidget);
      expect(controller.page, 2);
      expect(changed, [1, 2]);
    });

    testWidgets('a turn asked for in the frame another ends in runs its '
        'course', (tester) async {
      const duration = Duration(milliseconds: 400);
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller, duration: duration));
      controller.nextPage();
      // A ticker started after the turn's ticks after it in each frame, and
      // a turn ends in the first frame past its duration.
      late final Ticker ticker;
      ticker = tester.createTicker((elapsed) {
        if (elapsed <= duration) return;
        ticker.stop();
        controller.nextPage();
      })..start();
      addTearDown(ticker.dispose);
      await tester.pump();

      await tester.pump(duration + const Duration(milliseconds: 1));
      expect(controller.page, 1);
      expect(changed, [1]);

      await tester.pump(duration ~/ 2);
      expect(controller.page, 1);
      await tester.pumpAndSettle();
      expect(controller.page, 2);
      expect(changed, [1, 2]);
    });

    testWidgets('a listener told of a page finds the next turn started and '
        'turns on from it', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));
      var asked = false;
      var ended = false;
      controller.addListener(() {
        if (asked) return;
        asked = true;
        controller.nextPage().then((_) => ended = true);
      });

      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      // Ends the turn to page 1, of which the listener is told, and turns to
      // page 3: the listener's turn goes on from there.
      controller.animateToPage(3);
      await tester.pumpAndSettle();

      expect(controller.page, 4);
      expect(ended, isTrue);
      expect(changed, [1, 3, 4]);
    });

    testWidgets('jumpToPage drops a turn in progress', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));

      var turnDone = false;
      controller.nextPage().then((_) => turnDone = true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      controller.jumpToPage(4);
      await tester.pump();

      expect(tester.hasRunningAnimations, isFalse);
      expect(turnDone, isTrue);
      expect(page(4), findsOneWidget);
      expect(page(0), findsNothing);
      expect(page(1), findsNothing);
      expect(changed, [4]);
    });

    testWidgets('jumpToPage to the page a turn started from puts it back', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));

      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      controller.jumpToPage(0);
      await tester.pumpAndSettle();

      expect(page(0), findsOneWidget);
      expect(page(1), findsNothing);
      expect(controller.page, 0);
      expect(changed, isEmpty);
    });

    testWidgets('the controller tells its listeners once a page', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));
      var notified = 0;
      controller.addListener(() => notified++);

      controller.nextPage();
      await tester.pumpAndSettle();
      expect(notified, 1);

      controller.jumpToPage(3);
      await tester.pump();
      expect(notified, 2);
    });

    testWidgets('a turn takes the view\'s duration', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(
        view(
          controller: controller,
          duration: const Duration(milliseconds: 300),
        ),
      );

      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 290));
      expect(controller.page, 0);
      await tester.pump(const Duration(milliseconds: 20));
      expect(controller.page, 1);
    });

    testWidgets('a turn takes 650 milliseconds by default', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: PageTurnView.builder(
            controller: controller,
            itemCount: 5,
            itemBuilder: (context, index) => TestPage(index, created),
          ),
        ),
      );

      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 640));
      expect(controller.page, 0);
      await tester.pump(const Duration(milliseconds: 20));
      expect(controller.page, 1);
    });

    testWidgets('rejects a negative duration, naming the setting', (
      tester,
    ) async {
      await tester.pumpWidget(view(duration: const Duration(milliseconds: -1)));

      expect(
        tester.takeException(),
        isArgumentError.having((error) => error.name, 'name', 'duration'),
      );
    });
  });

  group('a controller and its view', () {
    testWidgets('isAttached is true exactly while the controller can turn the '
        'pages, and its listeners are told when that changes', (tester) async {
      final controller = controllerOn();
      var told = 0;
      controller.addListener(() => told++);
      expect(controller.isAttached, isFalse);
      expect(controller.nextPage, throwsStateError);

      // One page: nothing else the listeners hear of changes.
      await tester.pumpWidget(view(controller: controller, itemCount: 1));
      expect((controller.isAttached, told), (true, 1));
      await expectNoTurn(tester, controller.nextPage);

      await tester.pumpWidget(
        view(controller: controller, itemCount: 1, preloadPages: -1),
      );
      expect(tester.takeException(), isRangeError);
      expect((controller.isAttached, told), (false, 2));
      expect(controller.nextPage, throwsStateError);
    });

    testWidgets('a disposed controller is not attached and has no page '
        'either way, though its view is still built with it', (tester) async {
      final controller = PageTurnController(initialPage: 1);
      await tester.pumpWidget(view(controller: controller));
      expect(controller.isAttached, isTrue);

      controller.dispose();

      expect(controller.isAttached, isFalse);
      expect(controller.hasNextPage, isFalse);
      expect(controller.hasPreviousPage, isFalse);
      expect(controller.nextPage, throwsStateError);
    });

    test('a controller that controls no view rejects turns', () {
      final controller = controllerOn(2);

      expect(controller.page, 2);
      expect(controller.nextPage, throwsStateError);
      expect(controller.previousPage, throwsStateError);
      expect(() => controller.animateToPage(0), throwsStateError);
      expect(() => controller.jumpToPage(0), throwsStateError);
    });

    test('a controller rejects a negative initial page', () {
      expect(() => PageTurnController(initialPage: -1), throwsRangeError);
    });

    test('a controller starts on the first page unless it is given '
        'another', () {
      final controller = PageTurnController();
      addTearDown(controller.dispose);

      expect(controller.initialPage, 0);
      expect(controller.page, 0);
    });

    testWidgets('the controller tells its listeners when a view comes under '
        'it and when that view goes', (tester) async {
      final controller = controllerOn();
      var notified = 0;
      controller.addListener(() => notified++);

      await tester.pumpWidget(view(controller: controller));
      expect(notified, 1);

      await tester.pumpWidget(const SizedBox());
      expect(notified, 2);
    });

    testWidgets('a controller can be disposed as its view goes', (
      tester,
    ) async {
      await tester.pumpWidget(const Reader(builder: view));

      await tester.pumpWidget(const SizedBox());

      expect(tester.takeException(), isNull);
    });

    testWidgets('a controller disposed while its view is shown turns no '
        'page', (tester) async {
      final controller = PageTurnController();
      await tester.pumpWidget(view(controller: controller));
      controller.dispose();

      final saysDisposed = throwsA(
        isStateError.having(
          (error) => error.message,
          'message',
          contains('disposed'),
        ),
      );
      expect(controller.nextPage, saysDisposed);
      expect(controller.previousPage, saysDisposed);
      expect(() => controller.animateToPage(2), saysDisposed);
      expect(() => controller.jumpToPage(2), saysDisposed);
      await tester.pump();
      expect(page(0), findsOneWidget);
      expect(changed, isEmpty);
    });

    testWidgets('a controller controls one view at a time', (tester) async {
      final controller = controllerOn();
      final twoViews = isStateError.having(
        (error) => error.message,
        'message',
        contains('two PageTurnViews'),
      );
      await tester.pumpWidget(
        Column(
          children: [
            Expanded(child: view(controller: controller)),
            Expanded(child: view(controller: controller)),
          ],
        ),
      );

      expect(tester.takeException(), twoViews);
      expect(controller.nextPage, throwsA(twoViews));
      expect(controller.previousPage, throwsA(twoViews));
      expect(() => controller.animateToPage(1), throwsA(twoViews));
      expect(() => controller.jumpToPage(1), throwsA(twoViews));

      // Each view shows its own page: a drag on the first turns it alone.
      await pullAndLetGo(tester, const Offset(700, 150), const Offset(-400, 0));
      expect(page(1), findsOneWidget);
      expect(page(0), findsOneWidget);

      // With one view, the controller turns its pages.
      await tester.pumpWidget(
        Column(
          children: [Expanded(child: view(controller: controller))],
        ),
      );
      expect(tester.takeException(), isNull);
      controller.nextPage();
      await tester.pumpAndSettle();
      expect(page(2), findsOneWidget);
    });

    for (final (name, toFirst) in [
      ('the second of two views to the first', true),
      ('the first of two views to the second', false),
    ]) {
      testWidgets('a controller handed from $name leaves each on its page', (
        tester,
      ) async {
        final controller = controllerOn(3);
        var notified = 0;
        Widget views({required bool firstHasIt}) => Column(
          children: [
            Expanded(
              child: view(
                itemCount: 9,
                controller: firstHasIt ? controller : null,
              ),
            ),
            Expanded(
              child: view(
                itemCount: 9,
                controller: firstHasIt ? null : controller,
              ),
            ),
          ],
        );
        await tester.pumpWidget(views(firstHasIt: !toFirst));
        controller.addListener(() => notified++);
        expect(page(3), findsOneWidget);
        expect(page(0), findsOneWidget);

        await tester.pumpWidget(views(firstHasIt: toFirst));

        // The view that had the controller stays on page 3, and the
        // controller takes the page of the view it is given to.
        expect(tester.takeException(), isNull);
        expect(page(3), findsOneWidget);
        expect(page(0), findsOneWidget);
        expect(controller.page, 0);
        expect(notified, 1);
        expect(changed, isEmpty);

        controller.nextPage();
        await tester.pumpAndSettle();
        expect(page(3), findsOneWidget);
        expect(page(1), findsOneWidget);
      });
    }

    testWidgets('a view given another controller keeps its page', (
      tester,
    ) async {
      final first = controllerOn(1);
      final second = controllerOn(3);
      var secondNotified = 0;
      second.addListener(() => secondNotified++);
      await tester.pumpWidget(view(controller: first));
      var firstNotified = 0;
      first.addListener(() => firstNotified++);

      await tester.pumpWidget(view(controller: second));
      expect(page(1), findsOneWidget);
      expect(second.page, 1);
      expect(secondNotified, 1);
      expect(first.page, 1);
      expect(first.hasNextPage, isFalse);
      expect(firstNotified, 1);
      expect(first.nextPage, throwsStateError);
      expect(changed, isEmpty);

      second.nextPage();
      await tester.pumpAndSettle();
      expect(second.page, 2);
      expect(first.page, 1);
      expect(page(2), findsOneWidget);
    });

    testWidgets('a view given no controller in place of one keeps its page', (
      tester,
    ) async {
      final controller = controllerOn(2);
      await tester.pumpWidget(view(controller: controller));

      await tester.pumpWidget(view());
      expect(page(2), findsOneWidget);
      expect(controller.nextPage, throwsStateError);

      await pullAndLetGo(tester, nearTheRight, const Offset(-250, 0));
      expect(page(3), findsOneWidget);
      expect(controller.page, 2);
    });

    testWidgets('a controller keeps the page of a view that has gone', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));
      controller.animateToPage(3);
      await tester.pumpAndSettle();

      await tester.pumpWidget(const SizedBox());

      expect(controller.page, 3);
    });

    testWidgets('a view moved in the tree keeps the reader\'s place', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));
      controller.animateToPage(3);
      await tester.pumpAndSettle();

      // Wrapped in another widget, the view is built afresh in its new place
      // in the same frame as it leaves its old one.
      await tester.pumpWidget(
        Padding(
          padding: EdgeInsets.zero,
          child: view(controller: controller),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(page(3), findsOneWidget);
      expect(controller.page, 3);
      controller.nextPage();
      await tester.pumpAndSettle();
      expect(page(4), findsOneWidget);
    });

    testWidgets('rejects a controller on a page the view does not have', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));
      controller.jumpToPage(4);
      await tester.pump();
      await tester.pumpWidget(const SizedBox());

      await tester.pumpWidget(view(controller: controller, itemCount: 2));

      expect(tester.takeException(), isRangeError);
    });

    for (final (name, layout, itemCount, start) in const [
      ('a view of five pages on page 5', PageTurnLayout.single(), 5, 5),
      ('a book of five pages on page 5', PageTurnLayout.book(), 5, 5),
      (
        'a book of four pages with a cover on page 4',
        PageTurnLayout.book(cover: true),
        4,
        4,
      ),
      ('a book of one page on page 1', PageTurnLayout.book(), 1, 1),
    ]) {
      testWidgets('rejects a controller that would start $name', (
        tester,
      ) async {
        final controller = controllerOn(start);
        await tester.pumpWidget(
          view(controller: controller, layout: layout, itemCount: itemCount),
        );

        expect(tester.takeException(), isRangeError);
        expect(controller.page, start);
      });
    }

    testWidgets('a view that rejects its controller\'s page comes under no '
        'controller until it is given one on a page it has', (tester) async {
      const book = PageTurnLayout.book();
      final rejected = controllerOn(3);
      await tester.pumpWidget(
        view(controller: rejected, layout: book, itemCount: 2),
      );
      expect(tester.takeException(), isRangeError);
      expect(rejected.page, 3);
      expect(rejected.hasPreviousPage, isFalse);
      expect(rejected.previousPage, throwsStateError);
      expect(() => rejected.jumpToPage(0), throwsStateError);

      final taken = controllerOn(1);
      await tester.pumpWidget(
        view(controller: taken, layout: book, itemCount: 2),
      );
      expect(tester.takeException(), isNull);
      expect(page(0), findsOneWidget);
      expect(taken.page, 0);
      expect(rejected.page, 3);
      expect(changed, isEmpty);
    });

    testWidgets('a view given a page count that breaks its rule keeps its '
        'place', (tester) async {
      final controller = controllerOn(3);
      await tester.pumpWidget(view(controller: controller));

      await tester.pumpWidget(view(controller: controller, itemCount: -1));
      expect(tester.takeException(), isRangeError);
      expect(controller.page, 3);

      await tester.pumpWidget(view(controller: controller));
      expect(tester.takeException(), isNull);
      expect(page(3), findsOneWidget);
      expect(changed, isEmpty);
    });

    testWidgets('a view on a page it does not have shows it once it has it', (
      tester,
    ) async {
      final controller = controllerOn(7);
      await tester.pumpWidget(view(controller: controller, itemCount: 5));
      expect(tester.takeException(), isRangeError);

      // Built again, the view still has no page 7 to show.
      await tester.pumpWidget(view(controller: controller, itemCount: 6));
      expect(tester.takeException(), isRangeError);
      expect(controller.page, 7);

      await tester.pumpWidget(view(controller: controller, itemCount: 9));
      expect(tester.takeException(), isNull);
      expect(page(7), findsOneWidget);
      expect(changed, isEmpty);
    });

    testWidgets('a view given a setting that breaks its rule is under no '
        'controller, and goes on from where it was once the setting is '
        'mended', (tester) async {
      final controller = controllerOn(2);
      var told = 0;
      controller.addListener(() => told++);
      await tester.pumpWidget(view(controller: controller));
      expect(told, 1);

      await tester.pumpWidget(
        view(controller: controller, duration: const Duration(seconds: -1)),
      );
      expect(tester.takeException(), isArgumentError);
      expect(controller.page, 2);
      expect(controller.hasNextPage, isFalse);
      expect(controller.hasPreviousPage, isFalse);
      expect(told, 2);
      expect(controller.nextPage, throwsStateError);
      expect(() => controller.jumpToPage(0), throwsStateError);

      await tester.pumpWidget(view(controller: controller));
      expect(tester.takeException(), isNull);
      expect(page(2), findsOneWidget);
      expect(controller.hasNextPage, isTrue);
      expect(told, 3);
      controller.nextPage();
      await tester.pumpAndSettle();
      expect(page(3), findsOneWidget);
      expect(changed, [3]);
    });

    testWidgets('a controller given with a setting that breaks its rule is '
        'not taken until the setting is mended', (tester) async {
      final first = controllerOn(2);
      final second = controllerOn(4);
      var toldSecond = 0;
      second.addListener(() => toldSecond++);
      await tester.pumpWidget(view(controller: first));

      await tester.pumpWidget(
        view(controller: second, drag: const PageTurnDrag(flickSpeed: 0)),
      );
      expect(tester.takeException(), isArgumentError);
      expect(second.page, 4);
      expect(second.hasPreviousPage, isFalse);
      expect(toldSecond, 0);
      expect(first.page, 2);
      expect(first.hasNextPage, isFalse);

      await tester.pumpWidget(view(controller: second));
      expect(tester.takeException(), isNull);
      expect(page(2), findsOneWidget);
      expect(second.page, 2);
      expect(toldSecond, 1);
      expect(changed, isEmpty);
    });

    testWidgets('a turn in progress when the view is given a setting that '
        'breaks its rule is dropped', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));
      var ended = false;
      controller.nextPage().then((_) => ended = true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.pumpWidget(view(controller: controller, itemCount: -1));
      expect(tester.takeException(), isRangeError);
      expect(tester.hasRunningAnimations, isFalse);
      expect(ended, isTrue);
      expect(controller.page, 0);

      await tester.pumpWidget(view(controller: controller));
      expect(page(0), findsOneWidget);
      expect(page(1), findsNothing);
      expect(changed, isEmpty);
    });

    testWidgets('a view built with a setting that breaks its rule shows its '
        'pages once the setting is mended', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(
        view(controller: controller, drag: const PageTurnDrag(flickSpeed: 0)),
      );
      expect(tester.takeException(), isArgumentError);

      await tester.pumpWidget(view(controller: controller));
      expect(tester.takeException(), isNull);
      expect(page(0), findsOneWidget);
      controller.nextPage();
      await tester.pumpAndSettle();
      expect(page(1), findsOneWidget);
    });

    testWidgets('a view taken out mid-turn completes the turn\'s future', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));

      var done = false;
      controller.nextPage().then((_) => done = true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.pumpWidget(const SizedBox());
      await tester.pump();

      expect(done, isTrue);
      expect(controller.page, 0);
      expect(controller.nextPage, throwsStateError);
    });
  });

  group('telling of turns', () {
    /// What the view tells, in order, of the page shown and of turns.
    late List<String> told;
    setUp(() => told = []);

    Widget toldView(
      PageTurnController controller, {
      PageTurnLayout? layout,
      int? preloadPages,
      ValueChanged<int>? onPage,
      VoidCallback? onEnd,
    }) => view(
      controller: controller,
      layout: layout,
      preloadPages: preloadPages,
      onPageChanged: (page) {
        told.add('page $page');
        onPage?.call(page);
      },
      onTurnStart: (turn) => told.add('start ${turn.from} to ${turn.to}'),
      onTurnEnd: (turn) {
        told.add('end ${turn.page}${turn.completed ? '' : ', short'}');
        onEnd?.call();
      },
    );

    testWidgets('a turn that lands tells of its start, then of the page and '
        'the listeners, then of its end', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(toldView(controller));
      controller.addListener(() => told.add('listeners'));

      controller.nextPage();
      await tester.pumpAndSettle();

      expect(told, ['start 0 to 1', 'page 1', 'listeners', 'end 1']);
    });

    testWidgets('a page let go short of turning tells of an end that did not '
        'complete', (tester) async {
      await tester.pumpWidget(toldView(controllerOn()));

      await pullAndLetGo(tester, nearTheRight, const Offset(-100, 0));

      expect(told, ['start 0 to 1', 'end 0, short']);
    });

    testWidgets('a turn a screen reader starts tells of its start and its '
        'end', (tester) async {
      await tester.pumpWidget(toldView(controllerOn()));

      tester.semantics.scrollLeft(
        scrollable: offering(SemanticsAction.scrollLeft),
      );
      await tester.pumpAndSettle();

      expect(told, ['start 0 to 1', 'page 1', 'end 1']);
    });

    testWidgets('a turn tells what started it: a drag, the controller or a '
        'screen reader', (tester) async {
      final causes = <PageTurnCause>[];
      final controller = controllerOn();
      await tester.pumpWidget(
        view(
          controller: controller,
          onTurnStart: (turn) => causes.add(turn.cause),
        ),
      );

      await pullAndLetGo(tester, nearTheRight, const Offset(-400, 0));
      controller.nextPage();
      await tester.pumpAndSettle();
      controller.animateToPage(0);
      await tester.pumpAndSettle();
      tester.semantics.scrollLeft(
        scrollable: offering(SemanticsAction.scrollLeft),
      );
      await tester.pumpAndSettle();

      expect(causes, [
        PageTurnCause.drag,
        PageTurnCause.controller,
        PageTurnCause.controller,
        PageTurnCause.screenReader,
      ]);
    });

    testWidgets('a turn that another takes the place of ends before the other '
        'starts', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(toldView(controller));

      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      controller.nextPage();
      await tester.pumpAndSettle();

      expect(told, [
        'start 0 to 1',
        'page 1',
        'end 1',
        'start 1 to 2',
        'page 2',
        'end 2',
      ]);
    });

    testWidgets('a turn started as the app is told of an end is told of '
        'after it', (tester) async {
      final controller = controllerOn();
      var advances = 1;
      await tester.pumpWidget(
        toldView(
          controller,
          onEnd: () {
            if (advances-- > 0) controller.nextPage();
          },
        ),
      );

      controller.nextPage();
      await tester.pumpAndSettle();

      expect(told, [
        'start 0 to 1',
        'page 1',
        'end 1',
        'start 1 to 2',
        'page 2',
        'end 2',
      ]);
    });

    testWidgets('a turn started as the app is told of the page a turn lands '
        'on is told of after that turn\'s end', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(
        toldView(
          controller,
          onPage: (page) {
            if (page == 1) controller.nextPage();
          },
        ),
      );

      controller.nextPage();
      await tester.pumpAndSettle();

      expect(told, [
        'start 0 to 1',
        'page 1',
        'end 1',
        'start 1 to 2',
        'page 2',
        'end 2',
      ]);
    });

    testWidgets('a turn a listener starts is told of once that listener has '
        'returned', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(
        toldView(
          controller,
          onPage: (page) {
            if (page != 1) return;
            controller.nextPage();
            told.add('listener done');
          },
        ),
      );

      controller.nextPage();
      await tester.pumpAndSettle();

      expect(told.take(5), [
        'start 0 to 1',
        'page 1',
        'listener done',
        'end 1',
        'start 1 to 2',
      ]);
    });

    testWidgets('once a callback turns the pages, each later callback is '
        'still given its own change, and the controller the page now', (
      tester,
    ) async {
      final controller = controllerOn();
      var turned = false;
      await tester.pumpWidget(
        toldView(
          controller,
          onPage: (page) {
            if (turned) return;
            turned = true;
            controller.nextPage();
          },
          onEnd: () => told.add('controller on ${controller.page}'),
        ),
      );
      controller.addListener(() => told.add('listeners on ${controller.page}'));

      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      controller.animateToPage(3);
      await tester.pumpAndSettle();

      expect(told, [
        'start 0 to 1',
        'page 1',
        'listeners on 3',
        'end 1',
        'controller on 3',
        'start 1 to 3',
        'page 3',
        'end 3',
        'controller on 3',
        'start 3 to 4',
        'page 4',
        'listeners on 4',
        'end 4',
        'controller on 4',
      ]);
    });

    testWidgets('a turn dropped as the view is built with a setting that '
        'breaks its rule tells of its end once the frame is done', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(toldView(controller));
      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.pumpWidget(toldView(controller, preloadPages: -1));

      expect(tester.takeException(), isRangeError);
      expect(told, ['start 0 to 1', 'end 0, short']);
    });

    testWidgets('a turn the view drops as it is built tells of its end once '
        'the frame is done, so the app may call setState then', (tester) async {
      final controller = controllerOn();
      late StateSetter rebuild;
      Widget laidOut(PageTurnLayout layout) => StatefulBuilder(
        builder: (context, setState) {
          rebuild = setState;
          return toldView(
            controller,
            layout: layout,
            onEnd: () => rebuild(() {}),
          );
        },
      );
      await tester.pumpWidget(laidOut(const PageTurnLayout.single()));
      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.pumpWidget(laidOut(const PageTurnLayout.book()));

      expect(tester.takeException(), isNull);
      expect(told, ['start 0 to 1', 'end 0, short']);
    });

    testWidgets('jumpToPage during a turn tells of the page, then of the '
        'turn\'s end', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(toldView(controller));
      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      controller.jumpToPage(3);

      expect(told, ['start 0 to 1', 'page 3', 'end 3, short']);
    });

    testWidgets('a dropped turn\'s end is told before the start of a turn '
        'that onPageChanged starts as it hears of the page', (tester) async {
      final controller = controllerOn(3);
      Widget build({PageTurnLayout? layout, bool turnOn = false}) => view(
        controller: controller,
        itemCount: 6,
        layout: layout,
        onPageChanged: (page) {
          told.add('page $page');
          if (turnOn && page == 2) controller.nextPage();
        },
        onTurnStart: (turn) => told.add('start ${turn.from} to ${turn.to}'),
        onTurnEnd: (turn) =>
            told.add('end ${turn.page}${turn.completed ? '' : ', short'}'),
      );
      await tester.pumpWidget(build());
      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // The book shows page 3 at 2, and drops the turn.
      await tester.pumpWidget(
        build(layout: const PageTurnLayout.book(), turnOn: true),
      );
      await tester.pumpAndSettle();

      expect(told, [
        'start 3 to 4',
        'page 2',
        'end 2, short',
        'start 2 to 4',
        'page 4',
        'end 4',
      ]);
    });

    testWidgets('a dropped turn\'s end is told before the start of a turn '
        'that a controller listener starts as it hears of the page', (
      tester,
    ) async {
      final controller = controllerOn(3);
      var turnBack = false;
      controller.addListener(() {
        if (!turnBack || controller.page != 2) return;
        turnBack = false;
        controller.previousPage();
      });
      Widget build({required int itemCount}) => view(
        controller: controller,
        itemCount: itemCount,
        onPageChanged: (page) => told.add('page $page'),
        onTurnStart: (turn) => told.add('start ${turn.from} to ${turn.to}'),
        onTurnEnd: (turn) =>
            told.add('end ${turn.page}${turn.completed ? '' : ', short'}'),
      );
      await tester.pumpWidget(build(itemCount: 6));
      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // Down to three pages: the view shows its last, 2, and drops the turn.
      turnBack = true;
      await tester.pumpWidget(build(itemCount: 3));
      await tester.pumpAndSettle();

      expect(told, [
        'start 3 to 4',
        'page 2',
        'end 2, short',
        'start 2 to 1',
        'page 1',
        'end 1',
      ]);
    });

    for (final cause in ['maxTurnTo', 'itemBuilder']) {
      testWidgets('a view whose $cause throws while a finger holds a page is '
          'under no controller, ends the turn, and gives taps to its pages '
          'once mended', (tester) async {
        final controller = controllerOn();
        var broken = false, tapped = false;
        Widget build() => view(
          controller: controller,
          maxTurnTo: (page) => broken && cause == 'maxTurnTo' ? 2 : 1,
          itemBuilder: (context, index) {
            if (broken && cause == 'itemBuilder') throw StateError('page');
            return GestureDetector(
              onTap: () => tapped = true,
              child: TestPage(index, created),
            );
          },
          onTurnStart: (turn) => told.add('start'),
          onTurnEnd: (turn) => told.add('end'),
        );
        await tester.pumpWidget(build());
        final (gesture, time) = await pull(
          tester,
          nearTheRight,
          const Offset(-300, 0),
        );

        broken = true;
        await tester.pumpWidget(build());
        expect(tester.takeException(), isNotNull);
        expect(controller.isAttached, isFalse);
        await gesture.up(timeStamp: time + atRest);
        await tester.pump(const Duration(seconds: 5));
        tester.takeException();

        broken = false;
        await tester.pumpWidget(build());
        await tester.pump(const Duration(seconds: 5));
        await tester.tapAt(middle);

        expect(controller.isAttached, isTrue);
        expect(told, ['start', 'end']);
        expect(tapped, isTrue);
      });
    }

    testWidgets('a callback that throws is reported, and the notices after it '
        'are told all the same', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(
        view(
          controller: controller,
          onPageChanged: (page) {
            told.add('page $page');
            throw StateError('the app');
          },
          onTurnEnd: (turn) => told.add('end ${turn.page}'),
        ),
      );

      controller.nextPage();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isStateError);
      expect(told, ['page 1', 'end 1']);
    });

    testWidgets('a drag that takes over a running turn tells of that turn\'s '
        'end before its own start', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(toldView(controller));
      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await pullAndLetGo(tester, nearTheRight, const Offset(-400, 0));

      expect(told, [
        'start 0 to 1',
        'page 1',
        'end 1',
        'start 1 to 2',
        'page 2',
        'end 2',
      ]);
    });

    test('the details of a turn name their values', () {
      expect(
        const PageTurnStartDetails(
          from: 1,
          to: 2,
          cause: PageTurnCause.screenReader,
        ).toString(),
        'PageTurnStartDetails(from: 1, to: 2, cause: screenReader)',
      );
      expect(
        const PageTurnEndDetails(page: 2, completed: false).toString(),
        'PageTurnEndDetails(page: 2, completed: false)',
      );
    });

    testWidgets('a view disposed while a page turns tells of no end', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(toldView(controller));
      controller.nextPage();
      await tester.pump();

      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();

      expect(told, ['start 0 to 1']);
    });
  });

  group('whether the controller has a next and a previous page', () {
    // The pages the controller reports as its view turns to its end, each
    // with whether it then has a previous and a next page.
    for (final (name, layout, itemCount, shown) in [
      (
        'one page at a time',
        const PageTurnLayout.single(),
        3,
        [(0, false, true), (1, true, true), (2, true, false)],
      ),
      (
        'a book whose last page stands alone',
        const PageTurnLayout.book(),
        5,
        [(0, false, true), (2, true, true), (4, true, false)],
      ),
      (
        'a book that ends on two pages',
        const PageTurnLayout.book(),
        4,
        [(0, false, true), (2, true, false)],
      ),
      (
        'a book with a cover that ends on two pages',
        const PageTurnLayout.book(cover: true),
        5,
        [(0, false, true), (1, true, true), (3, true, false)],
      ),
      (
        'a book with a cover whose last page stands alone',
        const PageTurnLayout.book(cover: true),
        4,
        [(0, false, true), (1, true, true), (3, true, false)],
      ),
      ('one page', const PageTurnLayout.single(), 1, [(0, false, false)]),
      ('no pages', const PageTurnLayout.single(), 0, [(0, false, false)]),
    ]) {
      testWidgets('follows the pages shown: $name', (tester) async {
        final controller = controllerOn();
        await tester.pumpWidget(
          view(controller: controller, layout: layout, itemCount: itemCount),
        );

        final reported = <(int, bool, bool)>[];
        for (var turn = 0; turn < shown.length; turn++) {
          reported.add((
            controller.page,
            controller.hasPreviousPage,
            controller.hasNextPage,
          ));
          controller.nextPage();
          await tester.pumpAndSettle();
        }

        expect(reported, shown);
        expect(controller.page, shown.last.$1);
      });
    }

    testWidgets('in the frame a view takes another\'s place, is that of the '
        'view that takes it', (tester) async {
      final controller = controllerOn(1);
      final seen = <(bool, bool)>[];
      // A view of [itemCount] pages laid out by [layout], each count a view of
      // its own, and after it a widget that asks the controller as it is
      // built.
      Widget tree({required int itemCount, required PageTurnLayout layout}) =>
          Column(
            textDirection: TextDirection.ltr,
            children: [
              Expanded(
                child: KeyedSubtree(
                  key: ValueKey(itemCount),
                  child: view(
                    controller: controller,
                    itemCount: itemCount,
                    layout: layout,
                  ),
                ),
              ),
              Builder(
                builder: (context) {
                  seen.add((
                    controller.hasPreviousPage,
                    controller.hasNextPage,
                  ));
                  return const SizedBox(height: 1);
                },
              ),
            ],
          );

      // Page 1 of 2, then the book's first two pages of 5.
      await tester.pumpWidget(
        tree(itemCount: 2, layout: const PageTurnLayout.single()),
      );
      await tester.pumpWidget(
        tree(itemCount: 5, layout: const PageTurnLayout.book()),
      );

      expect(tester.takeException(), isNull);
      expect(seen, [(true, false), (false, true)]);
    });

    testWidgets('is false while the controller controls no view', (
      tester,
    ) async {
      final controller = controllerOn(1);
      expect(controller.hasNextPage, isFalse);
      expect(controller.hasPreviousPage, isFalse);

      await tester.pumpWidget(view(controller: controller));
      expect(controller.hasNextPage, isTrue);
      expect(controller.hasPreviousPage, isTrue);

      await tester.pumpWidget(const SizedBox());
      expect(controller.page, 1);
      expect(controller.hasNextPage, isFalse);
      expect(controller.hasPreviousPage, isFalse);
    });

    testWidgets('a widget built before the view finds it false, and is '
        'rebuilt once the view is built', (tester) async {
      final controller = controllerOn(1);
      final seen = <bool>[];
      await tester.pumpWidget(
        Column(
          children: [
            ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                seen.add(controller.hasNextPage);
                return const SizedBox(height: 1);
              },
            ),
            Expanded(child: view(controller: controller)),
          ],
        ),
      );
      expect(tester.takeException(), isNull);
      expect(seen, [false]);

      await tester.pump();
      expect(seen, [false, true]);
    });

    testWidgets('the controller tells its listeners when the view gains '
        'pages to turn to, or takes a layout that leaves it none', (
      tester,
    ) async {
      final controller = controllerOn(1);
      await tester.pumpWidget(view(controller: controller, itemCount: 2));
      var notified = 0;
      controller.addListener(() => notified++);
      expect(controller.hasNextPage, isFalse);

      await tester.pumpWidget(view(controller: controller, itemCount: 3));
      expect(controller.hasNextPage, isTrue);
      expect(notified, 1);

      // Built again as it is, the view has nothing to tell.
      await tester.pumpWidget(view(controller: controller, itemCount: 3));
      expect(notified, 1);

      // In a book, pages 1 and 2 of three are shown at 0 and 2: from page 1
      // the view shows pages 0 and 1, with page 2 after them.
      await tester.pumpWidget(
        view(
          controller: controller,
          itemCount: 3,
          layout: const PageTurnLayout.book(),
        ),
      );
      expect(controller.page, 0);
      expect(controller.hasPreviousPage, isFalse);
      expect(notified, 2);
      expect(changed, [0]);
    });
  });

  group('screen readers and reduced motion', () {
    testWidgets('scrolling toward the hinge turns on, and away turns back', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));

      tester.semantics.scrollLeft(
        scrollable: offering(SemanticsAction.scrollLeft),
      );
      await tester.pumpAndSettle();
      expect(controller.page, 1);

      tester.semantics.scrollRight(
        scrollable: offering(SemanticsAction.scrollRight),
      );
      await tester.pumpAndSettle();
      expect(controller.page, 0);
    });

    testWidgets('each page shown is an item of its own for a screen reader, '
        'under the view\'s', (tester) async {
      await tester.pumpWidget(view(layout: const PageTurnLayout.book()));

      expect(find.semantics.byLabel('Page 0'), findsOne);
      expect(find.semantics.byLabel('Page 1'), findsOne);
      final ofTheView = offering(SemanticsAction.scrollLeft).evaluate().single;
      expect(ofTheView.label, isEmpty);
      expect(ofTheView.childrenCount, 2);
    });

    testWidgets('offers only the actions that have a page to turn to', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller, itemCount: 2));

      expect(offering(SemanticsAction.scrollLeft), findsOne);
      expect(offering(SemanticsAction.scrollRight), findsNothing);

      // While a page turns, the actions are those of the page it turns to,
      // which a scroll action then turns from.
      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(offering(SemanticsAction.scrollLeft), findsNothing);
      expect(offering(SemanticsAction.scrollRight), findsOne);

      await tester.pumpAndSettle();
      expect(offering(SemanticsAction.scrollLeft), findsNothing);
      expect(offering(SemanticsAction.scrollRight), findsOne);
      expect(offering(SemanticsAction.scrollUp), findsNothing);
      expect(offering(SemanticsAction.scrollDown), findsNothing);
    });

    testWidgets('right to left, scrolling right turns on', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(
        view(controller: controller, textDirection: TextDirection.rtl),
      );

      expect(offering(SemanticsAction.scrollLeft), findsNothing);
      tester.semantics.scrollRight(
        scrollable: offering(SemanticsAction.scrollRight),
      );
      await tester.pumpAndSettle();

      expect(controller.page, 1);
    });

    testWidgets('over a top hinge, scrolling up turns on', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(
        view(controller: controller, edge: PageTurnEdge.top),
      );

      tester.semantics.scrollUp(scrollable: offering(SemanticsAction.scrollUp));
      await tester.pumpAndSettle();

      expect(controller.page, 1);
    });

    testWidgets('over a bottom hinge, scrolling down turns on', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(
        view(controller: controller, edge: PageTurnEdge.bottom),
      );

      tester.semantics.scrollDown(
        scrollable: offering(SemanticsAction.scrollDown),
      );
      await tester.pumpAndSettle();

      expect(controller.page, 1);
    });

    testWidgets('a turn ends at once where the device asks for less motion', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));

      controller.nextPage();
      await tester.pump();

      expect(controller.page, 1);
      expect(page(1), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('a turn ends at once where the app asks for less motion', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData.fromView(
            tester.view,
          ).copyWith(disableAnimations: true),
          child: view(controller: controller),
        ),
      );

      controller.nextPage();
      await tester.pump();

      expect(controller.page, 1);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('a dragged page let go part-way falls back or turns on at '
        'once where less motion is asked for', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));

      for (final (by, landsOn) in const [
        (Offset(-100, 0), 0),
        (Offset(-500, 0), 1),
      ]) {
        final (finger, time) = await pull(tester, nearTheRight, by);
        await finger.up(timeStamp: time + atRest);
        await tester.pump();

        expect(controller.page, landsOn, reason: '$by');
        expect(tester.hasRunningAnimations, isFalse, reason: '$by');
      }
    });

    testWidgets('a screen reader is told the page shown among the view\'s '
        'pages, and each page\'s place among them', (tester) async {
      final controller = controllerOn(2);
      await tester.pumpWidget(
        view(
          controller: controller,
          itemCount: 6,
          layout: const PageTurnLayout.book(),
        ),
      );

      final shown = offering(
        SemanticsAction.scrollLeft,
      ).evaluate().single.getSemanticsData();
      // The pages are 0 to 5; the book shows them at 0, 2 and 4.
      expect(
        (
          shown.scrollIndex,
          shown.scrollChildCount,
          shown.scrollPosition,
          shown.scrollExtentMin,
          shown.scrollExtentMax,
        ),
        (2, 6, 2.0, 0.0, 4.0),
      );
      for (final index in [2, 3]) {
        expect(
          find.semantics.byLabel('Page $index').evaluate().single.indexInParent,
          index,
        );
      }
    });

    testWidgets('a turn runs its whole length where the device asks for less '
        'motion and the app does not', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final controller = controllerOn();
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData.fromView(
            tester.view,
          ).copyWith(disableAnimations: false),
          child: view(controller: controller),
        ),
      );

      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(controller.page, 0);
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpAndSettle();
      expect(controller.page, 1);
    });
  });
}
