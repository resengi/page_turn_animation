import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:page_turn_animation/page_turn_animation.dart';

import 'page_turn_view_harness.dart';

void main() {
  useViewHarness();

  group('pages', () {
    testWidgets('shows the first page and builds no other', (tester) async {
      await tester.pumpWidget(view(preloadPages: 0));

      expect(page(0), findsOneWidget);
      expect(created, [0]);
      expect(changed, isEmpty);
    });

    testWidgets('starts on the controller\'s initial page', (tester) async {
      final controller = controllerOn(3);
      await tester.pumpWidget(view(controller: controller, preloadPages: 0));

      expect(page(3), findsOneWidget);
      expect(controller.page, 3);
      expect(created, [3]);
    });

    testWidgets('rejects an initial page the view does not have', (
      tester,
    ) async {
      final controller = controllerOn(5);
      await tester.pumpWidget(view(controller: controller));

      expect(tester.takeException(), isRangeError);
    });

    testWidgets('given an unbounded height, says first that it needs a '
        'bounded one', (tester) async {
      final errors = <FlutterErrorDetails>[];
      final onError = FlutterError.onError;
      FlutterError.onError = errors.add;
      await tester.pumpWidget(Column(children: [view()]));
      FlutterError.onError = onError;

      expect(
        '${errors.first.exception}',
        contains('A PageTurnView was given unbounded constraints'),
      );
    });

    testWidgets('fills its space, with pages and with none', (tester) async {
      for (final itemCount in [5, 0]) {
        await tester.pumpWidget(Center(child: view(itemCount: itemCount)));

        expect(tester.getSize(find.byType(PageTurnView)), const Size(800, 600));
      }
    });

    testWidgets('has no baseline for the widgets beside it to line up on', (
      tester,
    ) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  const Text('Beside'),
                  SizedBox(width: 300, height: 300, child: view()),
                ],
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(PageTurnView)), const Size(300, 300));
    });

    testWidgets('shows the error of a builder that throws for one page in '
        'place of all its pages', (tester) async {
      await tester.pumpWidget(
        view(
          itemBuilder: (context, index) =>
              index == 1 ? throw StateError('page 1') : Text('Page $index'),
        ),
      );

      expect(tester.takeException(), isStateError);
      final error = find.descendant(
        of: find.byType(PageTurnView),
        matching: find.byType(ErrorWidget),
      );
      expect(tester.widget<ErrorWidget>(error).message, contains('page 1'));
      expect(page(0), findsNothing);
    });

    testWidgets('shows nothing with no pages', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(itemCount: 0, controller: controller));

      expect(created, isEmpty);
      expect(controller.page, 0);
      await expectNoTurn(tester, controller.nextPage);
      await expectNoTurn(tester, controller.previousPage);
      expect(() => controller.jumpToPage(0), throwsRangeError);
      expect(() => controller.animateToPage(0), throwsRangeError);
      expect(changed, isEmpty);
    });

    // A book's pages are often still loading as the view is first built.
    for (final (name, layout, lowest) in const [
      ('a page at a time', PageTurnLayout.single(), 3),
      ('as a book', PageTurnLayout.book(), 2),
    ]) {
      testWidgets('with no pages yet, shows none and keeps the controller\'s '
          'page, then starts on it once it has pages, $name', (tester) async {
        final controller = controllerOn(3);
        var told = 0;
        controller.addListener(() => told++);
        await tester.pumpWidget(
          view(itemCount: 0, controller: controller, layout: layout),
        );
        expect(created, isEmpty);
        expect(controller.page, 3);
        expect(controller.isAttached, isTrue);
        expect(controller.hasNextPage, isFalse);
        expect(told, 1);

        await tester.pumpWidget(
          view(itemCount: 10, controller: controller, layout: layout),
        );
        expect(page(3), findsOneWidget);
        expect(controller.page, lowest);
        expect(controller.hasNextPage, isTrue);
        expect(told, 2);
        expect(changed, isEmpty);
      });
    }

    testWidgets('with no pages yet, rejects the controller\'s page once it '
        'has pages without it', (tester) async {
      final controller = controllerOn(3);
      await tester.pumpWidget(view(itemCount: 0, controller: controller));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(view(itemCount: 2, controller: controller));
      expect(tester.takeException(), isRangeError);
      expect(controller.page, 3);
    });

    testWidgets('rejects a negative page count, naming the setting', (
      tester,
    ) async {
      await tester.pumpWidget(view(itemCount: -1));

      expect(
        tester.takeException(),
        isArgumentError.having((error) => error.name, 'name', 'itemCount'),
      );
    });

    testWidgets('shows its last page when it loses the page shown', (
      tester,
    ) async {
      final controller = controllerOn(4);
      await tester.pumpWidget(view(controller: controller));
      await tester.pumpWidget(view(controller: controller, itemCount: 2));
      await tester.pump();

      expect(page(1), findsOneWidget);
      expect(controller.page, 1);
      expect(changed, [1]);
    });

    testWidgets('onPageChanged may call setState when it is told the view '
        'has lost the page shown', (tester) async {
      final controller = controllerOn(4);
      var itemCount = 5;
      var builds = 0;
      late StateSetter rebuild;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) {
            builds++;
            rebuild = setState;
            return view(
              controller: controller,
              itemCount: itemCount,
              onPageChanged: (page) => setState(() => changed.add(page)),
            );
          },
        ),
      );

      rebuild(() => itemCount = 2);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(changed, [1]);
      await tester.pump();
      expect(builds, 3);
    });

    testWidgets('shows its last page when it loses the page shown, having '
        'had fewer pages before', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller, itemCount: 3));
      await tester.pumpWidget(view(controller: controller, itemCount: 8));
      controller.jumpToPage(7);
      await tester.pump();

      await tester.pumpWidget(view(controller: controller, itemCount: 5));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(page(4), findsOneWidget);
      expect(controller.page, 4);
      expect(changed, [7, 4]);
    });

    testWidgets('shows nothing, on page 0, when it loses every page', (
      tester,
    ) async {
      final controller = controllerOn(3);
      await tester.pumpWidget(view(controller: controller));
      await tester.pumpWidget(view(controller: controller, itemCount: 0));
      await tester.pump();

      expect(find.byType(TestPage), findsNothing);
      expect(controller.page, 0);
      expect(changed, [0]);
    });

    // A turn from page [from] to page [to] of five, part-way through which
    // the view keeps [itemCount] pages and shows page [shown].
    for (final (name, from, to, itemCount, shown) in const [
      ('drops a turn to a page it loses', 0, 4, 3, 0),
      ('drops a turn back from a page it loses', 4, 3, 4, 3),
    ]) {
      testWidgets(name, (tester) async {
        final controller = controllerOn(from);
        await tester.pumpWidget(view(controller: controller));

        var done = false;
        controller.animateToPage(to).then((_) => done = true);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpWidget(
          view(controller: controller, itemCount: itemCount),
        );

        // Dropped, not left to fall back: nothing runs on.
        expect(tester.hasRunningAnimations, isFalse);
        expect(done, isTrue);
        expect(page(shown), findsOneWidget);
        expect(controller.page, shown);
        expect(changed, [if (shown != from) shown]);
      });
    }
  });

  group('the hinge', () {
    testWidgets('a turn in progress when the hinge changes is dropped', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));
      var ended = false;
      controller.nextPage().then((_) => ended = true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.pumpWidget(
        view(controller: controller, edge: PageTurnEdge.top),
      );

      // Dropped, not left to fall back: nothing runs on.
      expect(tester.hasRunningAnimations, isFalse);
      expect(ended, isTrue);
      expect(page(0), findsOneWidget);
      expect(page(1), findsNothing);
      expect(controller.page, 0);
      expect(changed, isEmpty);
    });

    testWidgets('a turn in progress when the reading direction turns the '
        'hinge is dropped', (tester) async {
      final controller = controllerOn();
      // The same widget each time: the reading direction alone changes.
      final same = PageTurnView.builder(
        controller: controller,
        itemCount: 5,
        itemBuilder: (context, index) => TestPage(index, created),
        onPageChanged: changed.add,
      );
      await tester.pumpWidget(
        Directionality(textDirection: TextDirection.ltr, child: same),
      );
      var ended = false;
      controller.nextPage().then((_) => ended = true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      await tester.pumpWidget(
        Directionality(textDirection: TextDirection.rtl, child: same),
      );

      // Dropped, not left to fall back: nothing runs on.
      expect(tester.hasRunningAnimations, isFalse);
      expect(ended, isTrue);
      expect(page(0), findsOneWidget);
      expect(controller.page, 0);
      expect(changed, isEmpty);
    });

    testWidgets('with an edge, the view needs no reading direction', (
      tester,
    ) async {
      await tester.pumpWidget(
        const PageTurnView.builder(
          edge: PageTurnEdge.left,
          itemCount: 5,
          itemBuilder: tinted,
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(ColoredBox), findsOneWidget);
    });

    testWidgets('with no edge, the view needs a reading direction, and is '
        'under no controller without one', (tester) async {
      final controller = controllerOn(1);
      var told = 0;
      controller.addListener(() => told++);
      // A book, which shows page 1 beside page 0: the controller is on page
      // 0 once the view is under it, and not before.
      final noEdge = PageTurnView.builder(
        controller: controller,
        layout: const PageTurnLayout.book(),
        itemCount: 5,
        itemBuilder: tinted,
      );
      Future<void> expectNoView({required int page}) async {
        await tester.pumpWidget(noEdge);
        expect(tester.takeException(), isFlutterError);
        expect(controller.page, page);
        expect(controller.hasNextPage, isFalse);
        expect(controller.nextPage, throwsStateError);
      }

      await expectNoView(page: 1);
      expect(told, 0);

      await tester.pumpWidget(
        Directionality(textDirection: TextDirection.ltr, child: noEdge),
      );
      expect(tester.takeException(), isNull);
      expect(controller.page, 0);
      expect(controller.hasNextPage, isTrue);
      expect(told, 1);

      // The reading direction goes from above the view that is shown.
      await expectNoView(page: 0);
      expect(told, 2);
    });
  });

  group('page state', () {
    testWidgets('a page built for a turn to it keeps its state when the turn '
        'ends', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller, preloadPages: 0));

      controller.nextPage();
      await tester.pump();
      final during = tester.state(find.widgetWithText(TestPage, 'Page 1'));

      await tester.pumpAndSettle();
      expect(tester.state(find.byType(TestPage)), same(during));
      expect(created, [0, 1]);
    });

    testWidgets('a page built for a turn back to it keeps its state when it '
        'turns into place', (tester) async {
      final controller = controllerOn(1);
      await tester.pumpWidget(view(controller: controller, preloadPages: 0));

      controller.previousPage();
      await tester.pump();
      final during = tester
          .stateList(find.byType(TestPage))
          .singleWhere((state) => (state.widget as TestPage).index == 0);

      await tester.pumpAndSettle();
      expect(tester.state(find.byType(TestPage)), same(during));
      expect(created, [1, 0]);
    });

    testWidgets('the page shown keeps its state when a turn from it starts', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller));
      final before = tester.state(find.byType(TestPage));

      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final during = tester
          .stateList(find.byType(TestPage))
          .singleWhere((state) => (state.widget as TestPage).index == 0);
      expect(during, same(before));
      await tester.pumpAndSettle();
    });
  });

  group('preloaded pages', () {
    testWidgets('are built out of sight on each side of the page shown', (
      tester,
    ) async {
      final controller = controllerOn(3);
      await tester.pumpWidget(
        view(controller: controller, itemCount: 9, preloadPages: 2),
      );

      expect(page(3), findsOneWidget);
      for (final index in [1, 2, 4, 5]) {
        expect(page(index), findsNothing);
        expect(page(index, outOfSight: true), findsOneWidget);
      }
      expect(created, unorderedEquals([1, 2, 3, 4, 5]));
    });

    testWidgets('stop at the first and last pages', (tester) async {
      await tester.pumpWidget(view(itemCount: 2, preloadPages: 3));

      expect(created, unorderedEquals([0, 1]));
    });

    testWidgets('keep their state when turned to', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller, preloadPages: 1));
      final outOfSight = tester.state(
        find.byWidgetPredicate(
          (widget) => widget is TestPage && widget.index == 1,
          skipOffstage: false,
        ),
      );

      controller.nextPage();
      await tester.pumpAndSettle();

      expect(tester.state(find.byType(TestPage)), same(outOfSight));
    });

    testWidgets('include the page turned from, which keeps its state', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller, preloadPages: 1));
      final first = tester.state(find.byType(TestPage));

      controller.nextPage();
      await tester.pumpAndSettle();
      expect(page(0), findsNothing);
      expect(page(0, outOfSight: true), findsOneWidget);

      controller.previousPage();
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(TestPage)), same(first));
      expect(created, unorderedEquals([0, 1, 2]));
    });

    testWidgets('a page further off than preloadPages is not kept', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(view(controller: controller, preloadPages: 1));

      controller.animateToPage(3);
      await tester.pumpAndSettle();

      expect(page(0, outOfSight: true), findsNothing);
      expect(page(2, outOfSight: true), findsOneWidget);
      expect(page(4, outOfSight: true), findsOneWidget);
    });

    testWidgets('are one on each side of the page shown, left to the view', (
      tester,
    ) async {
      final controller = controllerOn(3);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: PageTurnView.builder(
            controller: controller,
            itemCount: 9,
            itemBuilder: (context, index) => TestPage(index, created),
          ),
        ),
      );

      expect(page(3), findsOneWidget);
      expect(created, unorderedEquals([2, 3, 4]));
    });

    testWidgets('take no keyboard focus while they are out of sight', (
      tester,
    ) async {
      final focus = [for (var page = 0; page < 5; page++) FocusNode()];
      addTearDown(() {
        for (final node in focus) {
          node.dispose();
        }
      });
      final controller = controllerOn();
      await tester.pumpWidget(
        view(
          controller: controller,
          preloadPages: 1,
          itemBuilder: (context, index) => Focus(
            focusNode: focus[index],
            autofocus: index == 1,
            child: TestPage(index, created),
          ),
        ),
      );

      // Page 1 asks for the focus as it is built, out of sight.
      expect(focus[1].hasFocus, isFalse);
      focus[1].requestFocus();
      await tester.pump();
      expect(focus[1].hasFocus, isFalse);
      focus[0].requestFocus();
      await tester.pump();
      expect(focus[0].hasFocus, isTrue);

      // Page 0 goes out of sight and page 1 comes into it.
      controller.nextPage();
      await tester.pumpAndSettle();
      expect(focus[0].hasFocus, isFalse);
      expect(focus[1].hasFocus, isFalse);
      focus[1].requestFocus();
      await tester.pump();
      expect(focus[1].hasFocus, isTrue);
    });

    testWidgets('take no touches while they are out of sight', (tester) async {
      final controller = controllerOn();
      final taps = <int>[];
      // Page 0 takes no touches, and each page after it takes every one.
      await tester.pumpWidget(
        view(
          controller: controller,
          itemBuilder: (context, index) => index == 0
              ? const SizedBox()
              : GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => taps.add(index),
                ),
        ),
      );

      await tester.tapAt(middle);
      expect(taps, isEmpty);

      controller.nextPage();
      await tester.pumpAndSettle();
      await tester.tapAt(middle);
      expect(taps, [1]);
    });

    testWidgets('pause their animations while they are out of sight, which '
        'run on from where they would be once shown', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(
        view(
          controller: controller,
          itemBuilder: (context, index) => _Looping(index),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(_looped(0), 'Page 0 at 0.25');
      expect(_looped(1), 'Page 1 at 0.00');

      controller.jumpToPage(1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(_looped(1), 'Page 1 at 0.35');
      expect(_looped(0), 'Page 0 at 0.25');

      await tester.pump(const Duration(milliseconds: 200));
      controller.jumpToPage(0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(_looped(0), 'Page 0 at 0.65');
    });

    testWidgets('ask for no frames while out of sight, with the page shown '
        'still', (tester) async {
      await tester.pumpWidget(
        view(
          itemBuilder: (context, index) =>
              index == 1 ? _Looping(index) : Text('Page $index'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('rejects a negative number of them, naming the setting', (
      tester,
    ) async {
      await tester.pumpWidget(view(preloadPages: -1));

      expect(
        tester.takeException(),
        isArgumentError.having((error) => error.name, 'name', 'preloadPages'),
      );
    });
  });

  group('touches on a page', () {
    testWidgets('a tap on a button in the page goes to the button', (
      tester,
    ) async {
      var presses = 0;
      await tester.pumpWidget(
        view(
          itemBuilder: (context, index) => Align(
            alignment: Alignment.centerRight,
            child: GestureDetector(
              onTap: () => presses++,
              child: SizedBox(
                width: 200,
                height: 200,
                child: Text('Button $index'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Button 0'));
      await tester.pumpAndSettle();

      expect(presses, 1);
      expect(find.text('Button 0'), findsOneWidget);
      expect(changed, isEmpty);
    });

    testWidgets('a text field in a page takes the keyboard and its text', (
      tester,
    ) async {
      final text = TextEditingController();
      final focus = FocusNode();
      addTearDown(text.dispose);
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        view(
          itemBuilder: (context, index) => index != 0
              ? TestPage(index, created)
              : Center(
                  child: SizedBox(
                    width: 300,
                    child: EditableText(
                      controller: text,
                      focusNode: focus,
                      style: const TextStyle(fontSize: 20),
                      cursorColor: const Color(0xFF000000),
                      backgroundCursorColor: const Color(0xFF808080),
                    ),
                  ),
                ),
        ),
      );

      await tester.tap(find.byType(EditableText));
      await tester.pump();
      expect(focus.hasFocus, isTrue);
      await tester.enterText(find.byType(EditableText), 'a note');

      expect(text.text, 'a note');
      expect(changed, isEmpty);
    });

    testWidgets('a tap on a part of a page where nothing takes it also '
        'reaches what lies behind the view', (tester) async {
      var behind = 0;
      var onPage = 0;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => behind++,
              ),
              // A page with a detector in its middle and nothing around it.
              view(
                itemBuilder: (context, index) => Center(
                  child: GestureDetector(
                    onTap: () => onPage++,
                    child: Text('Page $index'),
                  ),
                ),
              ),
            ],
          ),
        ),
      );

      await tester.tapAt(const Offset(100, 100));
      expect((behind, onPage), (1, 0));

      await tester.tapAt(middle);
      expect((behind, onPage), (1, 1));
    });

    testWidgets('while a page turns, a tap on a page stops at the view, even '
        'where nothing in the page takes it', (tester) async {
      var behind = 0;
      var around = 0;
      final controller = controllerOn();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => behind++,
              ),
              GestureDetector(
                onTap: () => around++,
                child: view(
                  controller: controller,
                  itemBuilder: (context, index) => const SizedBox(),
                ),
              ),
            ],
          ),
        ),
      );
      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      // The tap reaches a detector around the view, and nothing behind it.
      await tester.tapAt(middle);
      expect((around, behind), (1, 0));

      // With no page turning, it goes through the page to what lies behind.
      await tester.pumpAndSettle();
      await tester.tapAt(middle);
      expect((around, behind), (1, 1));
    });

    testWidgets('a tap on the page itself turns nothing', (tester) async {
      await tester.pumpWidget(view());

      await tester.tapAt(nearTheRight);
      await tester.tapAt(const Offset(100, 300));
      await tester.pumpAndSettle();

      expect(page(0), findsOneWidget);
      expect(changed, isEmpty);
    });

    testWidgets('a page takes no taps while a page turns', (tester) async {
      final controller = controllerOn();
      var presses = 0;
      await tester.pumpWidget(
        view(
          controller: controller,
          itemBuilder: (context, index) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => presses++,
            child: Center(child: Text('Page $index')),
          ),
        ),
      );

      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(middle);
      expect(presses, 0);

      await tester.pumpAndSettle();
      await tester.tapAt(middle);
      expect(presses, 1);
    });
  });
}

/// A page that loops an animation over a second, saying how far through it
/// is.
class _Looping extends StatefulWidget {
  const _Looping(this.index);

  final int index;

  @override
  State<_Looping> createState() => _LoopingState();
}

class _LoopingState extends State<_Looping>
    with SingleTickerProviderStateMixin {
  late final _loop = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );

  @override
  void initState() {
    super.initState();
    _loop.repeat();
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _loop,
    builder: (context, _) =>
        Text('Page ${widget.index} at ${_loop.value.toStringAsFixed(2)}'),
  );
}

/// What [_Looping] page [index] says, shown or out of sight.
String? _looped(int index) => find
    .textContaining('Page $index at', skipOffstage: false)
    .evaluate()
    .map((element) => (element.widget as Text).data)
    .singleOrNull;
