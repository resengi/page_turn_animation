import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:page_turn_animation/page_turn_animation.dart';

import 'page_turn_view_harness.dart';

void main() {
  useViewHarness();

  const book = PageTurnLayout.book();

  /// Finds the front of [sheet], or its back.
  Finder front(int sheet, {bool outOfSight = false}) =>
      find.text('Front $sheet', skipOffstage: !outOfSight);
  Finder back(int sheet, {bool outOfSight = false}) =>
      find.text('Back $sheet', skipOffstage: !outOfSight);

  /// A side that says which it is, recording each time its state is created
  /// in [created]: the front of sheet k as 2k, its back as 2k + 1.
  Widget side(int sheet, {required bool isFront}) => _Side(
    isFront ? 'Front $sheet' : 'Back $sheet',
    onCreated: () => created.add(2 * sheet + (isFront ? 0 : 1)),
  );

  /// A view of [sheetCount] sheets whose sides say which they are, or as
  /// [frontBuilder] and [backBuilder] build them.
  Widget sheets({
    int sheetCount = 3,
    NullableIndexedWidgetBuilder? frontBuilder,
    NullableIndexedWidgetBuilder? backBuilder,
    bool plainBacks = false,
    PageTurnController? controller,
    PageTurnLayout layout = const PageTurnLayout.single(),
    int preloadPages = 1,
    Duration duration = const Duration(milliseconds: 650),
    Curve curve = Curves.decelerate,
    ValueChanged<PageTurnStartDetails>? onTurnStart,
  }) => Directionality(
    textDirection: TextDirection.ltr,
    child: PageTurnView.sheets(
      sheetCount: sheetCount,
      frontBuilder:
          frontBuilder ?? (context, index) => side(index, isFront: true),
      backBuilder: plainBacks
          ? null
          : backBuilder ?? (context, index) => side(index, isFront: false),
      controller: controller,
      onPageChanged: changed.add,
      onTurnStart: onTurnStart,
      layout: layout,
      preloadPages: preloadPages,
      duration: duration,
      curve: curve,
    ),
  );

  /// The pixels of a view of four sheets in [layout], from position [from],
  /// [at] into the [turn] it is given, which runs linearly over 400
  /// milliseconds. Each side is the [markedPage] of its number.
  Future<Uint8List> turning(
    WidgetTester tester, {
    required PageTurnLayout layout,
    required int from,
    required void Function(PageTurnController controller) turn,
    Duration at = const Duration(milliseconds: 240),
  }) async {
    final controller = controllerOn(from);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: sheets(
          sheetCount: 4,
          controller: controller,
          layout: layout,
          duration: const Duration(milliseconds: 400),
          curve: Curves.linear,
          frontBuilder: (context, index) => markedPage(2 * index),
          backBuilder: (context, index) => markedPage(2 * index + 1),
        ),
      ),
    );
    turn(controller);
    await tester.pump();
    await tester.pump(at);
    return pixelsOf(tester, key);
  }

  group('one sheet at a time', () {
    testWidgets('with no sheets yet, shows none and keeps the controller\'s '
        'position, then starts on it once it has sheets', (tester) async {
      final controller = controllerOn(2);
      await tester.pumpWidget(sheets(sheetCount: 0, controller: controller));
      expect(created, isEmpty);
      expect(controller.page, 2);

      await tester.pumpWidget(sheets(sheetCount: 4, controller: controller));
      expect(front(2), findsOneWidget);
      expect(controller.page, 2);
      expect(changed, isEmpty);
    });

    testWidgets('shows the front of the first sheet, with its back and the '
        'next sheet\'s front built out of sight', (tester) async {
      await tester.pumpWidget(sheets());

      expect(front(0), findsOneWidget);
      expect(back(0), findsNothing);
      expect(created..sort(), [0, 1, 2]);
    });

    testWidgets('a sheet that turns on is drawn as the engine draws it, with '
        'its back on its back', (tester) async {
      final drawn = await turning(
        tester,
        layout: const PageTurnLayout.single(),
        from: 0,
        turn: (controller) => controller.nextPage(),
      );

      final engine = await engineFrame(
        tester,
        flat: markedPage(2),
        face: markedPage(0),
        back: markedPage(1),
        progress: 0.6,
      );
      expect(drawn, equals(engine));
    });

    testWidgets('animateToPage turns the sheets between as one, the first\'s '
        'front on its face and the last\'s back on its back', (tester) async {
      final drawn = await turning(
        tester,
        layout: const PageTurnLayout.single(),
        from: 0,
        turn: (controller) => controller.animateToPage(3),
      );

      // Sheets 0 to 2 turn, over the front of sheet 3.
      final engine = await engineFrame(
        tester,
        flat: markedPage(6),
        face: markedPage(0),
        back: markedPage(5),
        progress: 0.6,
      );
      expect(drawn, equals(engine));
    });

    testWidgets('preloadPages of 2 keeps built the back a turn two sheets on '
        'shows', (tester) async {
      await tester.pumpWidget(sheets(preloadPages: 2));

      // The fronts of sheets 0 to 2, and the backs of sheet 0, which a turn
      // to the next shows, and of sheet 1, which a turn two on shows.
      expect(back(1, outOfSight: true), findsOneWidget);
      expect(created..sort(), [0, 1, 2, 3, 4]);
    });

    testWidgets('a sheet with a plain back turns as the engine draws a sheet '
        'with no back image', (tester) async {
      final controller = controllerOn();
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: sheets(
            controller: controller,
            duration: const Duration(milliseconds: 400),
            curve: Curves.linear,
            frontBuilder: (context, index) => markedPage(2 * index),
            plainBacks: true,
          ),
        ),
      );

      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 240));
      final turning = await pixelsOf(tester, key);

      final engine = await engineFrame(
        tester,
        flat: markedPage(2),
        face: markedPage(0),
        progress: 0.6,
      );
      expect(turning, equals(engine));
    });

    testWidgets('a sheet is drawn from pictures of its sides, and of its front '
        'alone where its back is plain', (tester) async {
      final (:held, most: _) = trackPictures();
      Future<int> heldPartWay({required bool plainBacks}) async {
        final controller = controllerOn();
        await tester.pumpWidget(
          sheets(
            controller: controller,
            backBuilder: plainBacks ? (context, index) => null : null,
          ),
        );
        controller.nextPage();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        final count = held();
        await tester.pumpWidget(const SizedBox());
        return count;
      }

      expect(await heldPartWay(plainBacks: false), 2);
      expect(await heldPartWay(plainBacks: true), 1);
    });

    testWidgets('a side built as null is plain paper in the view\'s '
        'background colour', (tester) async {
      const style = PageTurnStyle(backgroundColor: Color(0xFF80A0C0));
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: PageTurnView.sheets(
              sheetCount: 2,
              frontBuilder: (context, index) => null,
              style: style,
            ),
          ),
        ),
      );
      final paper = await pixelsOf(tester, key);

      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: ColoredBox(color: style.backgroundColor),
        ),
      );
      expect(paper, equals(await pixelsOf(tester, key)));
    });

    testWidgets('a screen reader is told the sheet shown among the view\'s '
        'sheets', (tester) async {
      await tester.pumpWidget(sheets(controller: controllerOn(1)));

      final shown = offering(
        SemanticsAction.scrollLeft,
      ).evaluate().single.getSemanticsData();
      expect(
        (
          shown.scrollIndex,
          shown.scrollChildCount,
          shown.scrollPosition,
          shown.scrollExtentMin,
          shown.scrollExtentMax,
        ),
        (1, 3, 1.0, 0.0, 2.0),
      );
      expect(
        find.semantics.byLabel('Front 1').evaluate().single.indexInParent,
        1,
      );
    });
  });

  group('in a book', () {
    testWidgets('shows the first sheet\'s front alone, on the side away from '
        'the spine', (tester) async {
      await tester.pumpWidget(sheets(layout: book));

      expect(front(0), findsOneWidget);
      expect(tester.getCenter(front(0)).dx, greaterThan(400));
      expect(back(0), findsNothing);
    });

    testWidgets('opens on the first sheet\'s front alone with a cover too', (
      tester,
    ) async {
      await tester.pumpWidget(
        sheets(layout: const PageTurnLayout.book(cover: true)),
      );

      expect(front(0), findsOneWidget);
      expect(tester.getCenter(front(0)).dx, greaterThan(400));
      expect(back(0), findsNothing);
    });

    testWidgets('each sheet\'s back faces the next sheet\'s front, and the '
        'last sheet\'s back stands alone', (tester) async {
      final controller = controllerOn();
      await tester.pumpWidget(sheets(controller: controller, layout: book));

      controller.nextPage();
      await tester.pumpAndSettle();
      expect(back(0), findsOneWidget);
      expect(tester.getCenter(back(0)).dx, lessThan(400));
      expect(front(1), findsOneWidget);
      expect(tester.getCenter(front(1)).dx, greaterThan(400));

      controller.jumpToPage(3);
      await tester.pump();
      expect(back(2), findsOneWidget);
      expect(find.textContaining('Front'), findsNothing);
    });

    testWidgets('the controller and the callbacks count positions: the sheets '
        'turned', (tester) async {
      final controller = controllerOn();
      final started = <String>[];
      await tester.pumpWidget(
        sheets(
          controller: controller,
          layout: book,
          onTurnStart: (turn) => started.add('${turn.from} to ${turn.to}'),
        ),
      );

      // One sheet turned shows the back of sheet 0 and the front of sheet 1.
      controller.nextPage();
      await tester.pumpAndSettle();
      expect(controller.page, 1);
      expect(changed, [1]);
      expect(started, ['0 to 1']);
      expect(
        () => controller.jumpToPage(4),
        throwsA(
          isRangeError.having(
            (error) => error.message,
            'message',
            contains('last built with 4 positions'),
          ),
        ),
      );
    });

    for (final (name, backTurn) in [
      ('as the turn on played backward', PageTurnBackTurn.reversed),
      ('with turnedOver, lifting the facing side', PageTurnBackTurn.turnedOver),
    ]) {
      testWidgets('animateToPage back turns the sheets between as one, $name', (
        tester,
      ) async {
        final turnedOver = backTurn == PageTurnBackTurn.turnedOver;
        final drawn = await turning(
          tester,
          layout: PageTurnLayout.book(backTurn: backTurn),
          from: 3,
          turn: (controller) => controller.animateToPage(1),
          at: const Duration(milliseconds: 160),
        );

        // Sheets 1 and 2 turn back, over the back of sheet 0 and the front
        // of sheet 3: front 1 on the face of the turn on, back 2 on its back.
        final engine = await engineFrame(
          tester,
          flat: Row(
            children: [
              Expanded(child: markedPage(1)),
              Expanded(child: markedPage(6)),
            ],
          ),
          face: markedPage(turnedOver ? 5 : 2),
          back: markedPage(turnedOver ? 2 : 5),
          box: turnedOver
              ? const Rect.fromLTWH(0, 0, 400, 600)
              : const Rect.fromLTWH(400, 0, 400, 600),
          progress: 0.4,
          direction: turnedOver
              ? PageTurnDirection.forward
              : PageTurnDirection.backward,
          edge: turnedOver ? PageTurnEdge.right : PageTurnEdge.left,
          completionAngle: PageTurnInputs.minCompletionAngle,
        );
        expect(drawn, equals(engine));
      });
    }

    testWidgets('a sheet\'s sides keep their state through its turns', (
      tester,
    ) async {
      final controller = controllerOn();
      await tester.pumpWidget(sheets(controller: controller, layout: book));

      controller.nextPage();
      await tester.pumpAndSettle();
      controller.previousPage();
      await tester.pumpAndSettle();
      controller.nextPage();
      await tester.pumpAndSettle();

      // Sheet 0's sides and sheet 1's front, under it, are each built once.
      expect(back(0), findsOneWidget);
      expect(front(1), findsOneWidget);
      expect(created.where((side) => side <= 2), unorderedEquals([0, 1, 2]));
    });

    testWidgets('a screen reader is told the position shown, and each side '
        'shown as an item of its own, at its place among the sides', (
      tester,
    ) async {
      await tester.pumpWidget(
        sheets(controller: controllerOn(2), layout: book),
      );

      final shown = offering(
        SemanticsAction.scrollLeft,
      ).evaluate().single.getSemanticsData();
      expect(
        (
          shown.scrollIndex,
          shown.scrollChildCount,
          shown.scrollPosition,
          shown.scrollExtentMin,
          shown.scrollExtentMax,
        ),
        (3, 6, 2.0, 0.0, 3.0),
      );
      for (final (label, index) in [('Back 1', 3), ('Front 2', 4)]) {
        expect(
          find.semantics.byLabel(label).evaluate().single.indexInParent,
          index,
        );
      }
    });

    testWidgets('a side of plain paper is an item for a screen reader too', (
      tester,
    ) async {
      await tester.pumpWidget(
        sheets(controller: controllerOn(2), layout: book, plainBacks: true),
      );

      final shown = offering(SemanticsAction.scrollLeft).evaluate().single;
      final items = <int?>[];
      shown.visitChildren((item) {
        items.add(item.indexInParent);
        return true;
      });
      expect(shown.getSemanticsData().scrollIndex, 3);
      expect(items, unorderedEquals([3, 4]));
    });
  });

  group('the layout changed', () {
    testWidgets('keeps the position shown, and from the book\'s last, where '
        'every sheet is turned, shows the last sheet', (tester) async {
      final controller = controllerOn(2);
      await tester.pumpWidget(sheets(controller: controller));

      await tester.pumpWidget(sheets(controller: controller, layout: book));
      expect(back(1), findsOneWidget);
      expect(front(2), findsOneWidget);
      expect(controller.page, 2);

      controller.jumpToPage(3);
      await tester.pump();
      await tester.pumpWidget(sheets(controller: controller));
      expect(front(2), findsOneWidget);
      expect(controller.page, 2);
      expect(changed, [3, 2]);
    });

    testWidgets('keeps each side\'s state', (tester) async {
      final controller = controllerOn(1);
      await tester.pumpWidget(sheets(controller: controller));
      final built = [...created];

      await tester.pumpWidget(sheets(controller: controller, layout: book));
      await tester.pumpWidget(sheets(controller: controller));

      expect(created, built);
    });
  });

  testWidgets('given sheets in place of pages, builds its sides anew, with '
      'none of the pages\' state', (tester) async {
    final controller = controllerOn();
    await tester.pumpWidget(view(controller: controller));

    await tester.pumpWidget(
      sheets(
        controller: controller,
        frontBuilder: (context, index) => TestPage(10 + index, created),
        plainBacks: true,
      ),
    );

    expect(page(10), findsOneWidget);
    expect(created, containsAll([10, 11]));
  });

  testWidgets('rejects a negative sheet count, naming the setting', (
    tester,
  ) async {
    await tester.pumpWidget(sheets(sheetCount: -1));

    expect(
      tester.takeException(),
      isArgumentError.having((error) => error.name, 'name', 'sheetCount'),
    );
  });

  testWidgets('a turn in progress when the view is given sheets in place of '
      'pages is dropped', (tester) async {
    final controller = controllerOn();
    await tester.pumpWidget(view(controller: controller));
    var ended = false;
    controller.nextPage().then((_) => ended = true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    await tester.pumpWidget(sheets(controller: controller));

    // Dropped, not left to fall back: nothing runs on.
    expect(tester.hasRunningAnimations, isFalse);
    expect(ended, isTrue);
    expect(front(0), findsOneWidget);
    expect(controller.page, 0);
    expect(changed, isEmpty);
  });

  testWidgets('a list of pages is shown and turned as a builder\'s', (
    tester,
  ) async {
    final controller = controllerOn();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: PageTurnView(
          controller: controller,
          children: [
            for (var index = 0; index < 3; index++) Text('Page $index'),
          ],
        ),
      ),
    );
    expect(page(0), findsOneWidget);

    controller.nextPage();
    await tester.pumpAndSettle();
    expect(page(1), findsOneWidget);
    expect(page(0), findsNothing);
    expect(controller.page, 1);
  });
}

/// A side that says [label] and calls [onCreated] each time its state is
/// created.
class _Side extends StatefulWidget {
  const _Side(this.label, {required this.onCreated});

  final String label;
  final VoidCallback onCreated;

  @override
  State<_Side> createState() => _SideState();
}

class _SideState extends State<_Side> {
  @override
  void initState() {
    super.initState();
    widget.onCreated();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFFFFFFFF),
    child: Center(child: Text(widget.label)),
  );
}
