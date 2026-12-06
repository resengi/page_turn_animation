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

  const paper = PageTurnStyle(backgroundColor: Color(0xFF80A0C0));

  /// A side with paper only in a block off its centre, in [colour]: the
  /// block's place shows which way round an outline of the side is drawn.
  Widget block(Color colour, {Alignment at = const Alignment(-0.6, -0.4)}) =>
      Align(
        alignment: at,
        child: SizedBox(
          width: 120,
          height: 80,
          child: ColoredBox(color: colour),
        ),
      );
  Widget blockOf(int sheet) => block(Color(0xFF203050 + 0x302010 * sheet));

  /// The outline of a [block], as plain paper across its sheet has it when
  /// the sheets turn over [edge].
  Widget outline(PageTurnEdge edge) => block(
    paper.backgroundColor,
    at: edge.isVerticalAxis
        ? const Alignment(-0.6, 0.4)
        : const Alignment(0.6, -0.4),
  );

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

    testWidgets('a plain front has the outline of its sheet\'s back, '
        'mirrored', (tester) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: PageTurnView.sheets(
              sheetCount: 2,
              frontBuilder: (context, index) => null,
              backBuilder: (context, index) => blockOf(index),
              style: paper,
            ),
          ),
        ),
      );
      final drawn = await pixelsOf(tester, key);

      await tester.pumpWidget(
        RepaintBoundary(key: key, child: outline(PageTurnEdge.left)),
      );
      expect(drawn, equals(await pixelsOf(tester, key)));
    });

    testWidgets('a turn of several sheets together has on its back the '
        'outline of the last sheet\'s front, or paper filling its box where '
        'that front is plain too, where the backs are plain: with no back '
        'builder, a back builder giving null, or pages', (tester) async {
      // Each front's block lies in a place of its own, so an outline shows
      // which front it is of.
      const places = [
        Alignment(-0.6, -0.4),
        Alignment(0.5, 0.5),
        Alignment(-0.2, 0.6),
        Alignment(0.3, -0.6),
      ];
      // The turn from the first sheet to the fourth, which runs linearly over
      // 400 milliseconds, at times through it. The view is placed to show
      // the sheets as they turn beyond it.
      Future<List<Uint8List>> frames(
        PageTurnView Function(PageTurnController controller) view,
      ) async {
        final controller = controllerOn();
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Padding(
                padding: const EdgeInsets.only(left: 400),
                child: view(controller),
              ),
            ),
          ),
        );
        controller.animateToPage(3);
        await tester.pump();
        final drawn = <Uint8List>[];
        for (var frame = 0; frame < 5; frame++) {
          await tester.pump(const Duration(milliseconds: 70));
          drawn.add(await pixelsOf(tester, key));
        }
        return drawn;
      }

      // The last sheet turned is sheet 2.
      for (final lastPlain in [false, true]) {
        Widget? frontOf(BuildContext context, int index) =>
            lastPlain && index == 2
            ? null
            : block(const Color(0xFF203050), at: places[index]);
        Widget outlineOf(BuildContext context, int index) =>
            lastPlain && index == 2
            ? ColoredBox(color: paper.backgroundColor)
            : block(
                paper.backgroundColor,
                at: Alignment(-places[index].x, places[index].y),
              );
        PageTurnView sheetsWith(
          PageTurnController controller, {
          NullableIndexedWidgetBuilder? backBuilder,
        }) => PageTurnView.sheets(
          sheetCount: 4,
          frontBuilder: frontOf,
          backBuilder: backBuilder,
          controller: controller,
          duration: const Duration(milliseconds: 400),
          curve: Curves.linear,
          style: paper,
        );
        final outlined = await frames(
          (controller) => sheetsWith(controller, backBuilder: outlineOf),
        );
        for (final plain in <PageTurnView Function(PageTurnController)>[
          (controller) => sheetsWith(controller),
          (controller) =>
              sheetsWith(controller, backBuilder: (context, index) => null),
          if (!lastPlain)
            (controller) => PageTurnView.builder(
              itemCount: 4,
              itemBuilder: (context, index) => frontOf(context, index)!,
              controller: controller,
              duration: const Duration(milliseconds: 400),
              curve: Curves.linear,
              style: paper,
            ),
        ]) {
          expect(
            await frames(plain),
            equals(outlined),
            reason: lastPlain ? 'last front plain' : 'last front a block',
          );
        }
      }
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

  group('plain paper in a book', () {
    /// A book of two sheets with plain backs, open on the back of the first
    /// facing the front of the second. Each front is the [blockOf] its sheet.
    Widget plainBacked({
      PageTurnController? controller,
      PageTurnEdge? edge,
      PageTurnLayout layout = book,
      NullableIndexedWidgetBuilder? frontBuilder,
    }) => Directionality(
      textDirection: TextDirection.ltr,
      child: PageTurnView.sheets(
        sheetCount: 2,
        frontBuilder: frontBuilder ?? (context, index) => blockOf(index),
        controller: controller ?? controllerOn(1),
        edge: edge,
        layout: layout,
        duration: const Duration(milliseconds: 400),
        curve: Curves.linear,
        style: paper,
      ),
    );

    /// The pixels of [toward] on the half of the view toward [edge] and
    /// [away] on the other half.
    Future<Uint8List> halves(
      WidgetTester tester,
      PageTurnEdge edge, {
      required Widget toward,
      required Widget away,
    }) async {
      final key = GlobalKey();
      final fromStart = edge == PageTurnEdge.left || edge == PageTurnEdge.top;
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: Flex(
            direction: edge.isVerticalAxis ? Axis.vertical : Axis.horizontal,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            textDirection: TextDirection.ltr,
            children: [
              Expanded(child: fromStart ? toward : away),
              Expanded(child: fromStart ? away : toward),
            ],
          ),
        ),
      );
      return pixelsOf(tester, key);
    }

    for (final edge in PageTurnEdge.values) {
      testWidgets('lying flat, has the outline of its sheet\'s other side, '
          'mirrored over the ${edge.name} edge', (tester) async {
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: plainBacked(edge: edge),
          ),
        );
        final drawn = await pixelsOf(tester, key);

        final sides = await halves(
          tester,
          edge,
          toward: outline(edge),
          away: blockOf(1),
        );
        expect(drawn, equals(sides));
      });
    }

    testWidgets('fills its box where its sheet\'s other side is plain too, '
        'or holds a platform view', (tester) async {
      for (final front in <Widget?>[null, const PlatformViewStandIn()]) {
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: plainBacked(
              frontBuilder: (context, index) =>
                  index == 0 ? front : blockOf(index),
            ),
          ),
        );
        final drawn = await pixelsOf(tester, key);

        final sides = await halves(
          tester,
          PageTurnEdge.left,
          toward: ColoredBox(color: paper.backgroundColor),
          away: blockOf(1),
        );
        expect(drawn, equals(sides));
      }
    });

    testWidgets('lifted by a turn back, keeps that outline on the turning '
        'sheet, which has its other side on its back', (tester) async {
      final controller = controllerOn(1);
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: plainBacked(
            controller: controller,
            layout: const PageTurnLayout.book(
              backTurn: PageTurnBackTurn.turnedOver,
            ),
          ),
        ),
      );

      controller.previousPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      final drawn = await pixelsOf(tester, key);

      // Sheet 0 turns back, off the half toward the edge, where nothing lies
      // under it. Early in the turn its plain side still faces the reader.
      final engine = await engineFrame(
        tester,
        flat: Row(
          children: [
            const Spacer(),
            Expanded(child: blockOf(1)),
          ],
        ),
        face: outline(PageTurnEdge.left),
        back: blockOf(0),
        box: const Rect.fromLTWH(0, 0, 400, 600),
        progress: 0.3,
        edge: PageTurnEdge.right,
        completionAngle: PageTurnInputs.minCompletionAngle,
        style: paper,
      );
      expect(drawn, equals(engine));
    });

    for (final (name, from, backTurn) in [
      ('on', 1, PageTurnBackTurn.reversed),
      ('back, played backward', 3, PageTurnBackTurn.reversed),
      ('back with turnedOver', 3, PageTurnBackTurn.turnedOver),
    ]) {
      testWidgets('on a turn of several sheets together, $name, each plain '
          'side has the outline of its own sheet\'s other side, as it has '
          'lying flat', (tester) async {
        // Each pictured side's block lies in a place of its own, so an
        // outline shows which side it is of: one at (x, y) is drawn across
        // its sheet at (−x, y).
        Widget at(double x, double y) =>
            block(const Color(0xFF203050), at: Alignment(x, y));
        Widget outlineAt(double x, double y) =>
            block(paper.backgroundColor, at: Alignment(-x, y));
        final fronts = <Widget?>[
          at(-0.6, -0.4),
          null,
          at(-0.2, 0.6),
          at(0.3, -0.6),
        ];
        final backs = <Widget?>[null, at(0.5, 0.5), null, null];
        final controller = controllerOn(from);
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: PageTurnView.sheets(
                sheetCount: 4,
                frontBuilder: (context, index) => fronts[index],
                backBuilder: (context, index) => backs[index],
                controller: controller,
                layout: PageTurnLayout.book(backTurn: backTurn),
                duration: const Duration(milliseconds: 400),
                curve: Curves.linear,
                style: paper,
              ),
            ),
          ),
        );

        controller.animateToPage(4 - from);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 160));
        final drawn = await pixelsOf(tester, key);

        // Sheets 1 and 2 turn together, over the back of sheet 0 and the
        // front of sheet 3: the plain front of sheet 1 in the outline of that
        // sheet's back, and the plain back of sheet 2 in the outline of that
        // sheet's front. A turn back with turnedOver lifts them back up, off
        // the half toward the edge.
        final front1 = outlineAt(0.5, 0.5);
        final back2 = outlineAt(-0.2, 0.6);
        final turnedOver = backTurn == PageTurnBackTurn.turnedOver;
        final engine = await engineFrame(
          tester,
          flat: Row(
            children: [
              Expanded(child: outlineAt(-0.6, -0.4)),
              Expanded(child: at(0.3, -0.6)),
            ],
          ),
          face: turnedOver ? back2 : front1,
          back: turnedOver ? front1 : back2,
          box: turnedOver
              ? const Rect.fromLTWH(0, 0, 400, 600)
              : const Rect.fromLTWH(400, 0, 400, 600),
          progress: 0.4,
          direction: from == 3 && !turnedOver
              ? PageTurnDirection.backward
              : PageTurnDirection.forward,
          edge: turnedOver ? PageTurnEdge.right : PageTurnEdge.left,
          completionAngle: PageTurnInputs.minCompletionAngle,
          style: paper,
        );
        expect(drawn, equals(engine));
      });
    }

    testWidgets('the side it takes its outline from is out of sight: found '
        'only off stage, with its animations paused, told to no screen '
        'reader and without the keyboard focus', (tester) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      final controller = controllerOn();
      await tester.pumpWidget(
        plainBacked(
          controller: controller,
          frontBuilder: (context, index) => index == 0
              ? Focus(focusNode: focus, child: const Looping(0))
              : blockOf(index),
        ),
      );
      focus.requestFocus();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Page 0 at 0.25'), findsOneWidget);
      expect(focus.hasFocus, isTrue);

      controller.nextPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final lent = looped(0);
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.textContaining('Page 0'), findsNothing);
      expect(looped(0), isNotNull);
      expect(looped(0), lent);
      expect(find.semantics.byLabel(RegExp('Page 0')), findsNothing);
      expect(focus.hasFocus, isFalse);
    });

    /// The layer the one outline in the view is painted in.
    ColorFilterLayer outlineIn(WidgetTester tester) =>
        tester.layers.whereType<ColorFilterLayer>().single;

    testWidgets('lying flat as a sheet turns, its outline is painted with the '
        'same layers each frame', (tester) async {
      final controller = controllerOn(2);
      await tester.pumpWidget(
        sheets(controller: controller, layout: book, plainBacks: true),
      );
      final outline = outlineIn(tester);
      final mirrored = outline.firstChild;
      expect(mirrored, isA<TransformLayer>());

      controller.nextPage();
      await tester.pump();
      for (var frame = 0; frame < 3; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(outlineIn(tester), same(outline));
        expect(outline.firstChild, same(mirrored));
      }
    });

    testWidgets('the layers of its outline are let go once it is covered, '
        'once its sheet turns and once the view is gone', (tester) async {
      final controller = controllerOn(2);
      await tester.pumpWidget(
        sheets(controller: controller, layout: book, plainBacks: true),
      );
      final covered = outlineIn(tester);
      final coveredMirror = covered.firstChild!;

      controller.nextPage();
      await tester.pumpAndSettle();
      final turning = outlineIn(tester);
      final turningMirror = turning.firstChild!;
      expect(turning, isNot(same(covered)));
      expect(covered.debugDisposed, isTrue);
      expect(coveredMirror.debugDisposed, isTrue);

      controller.previousPage();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final shown = outlineIn(tester);
      final shownMirror = shown.firstChild!;
      expect(shown, isNot(same(turning)));
      expect(turning.debugDisposed, isTrue);
      expect(turningMirror.debugDisposed, isTrue);

      await tester.pumpWidget(const SizedBox());
      expect(shown.debugDisposed, isTrue);
      expect(shownMirror.debugDisposed, isTrue);
    });

    testWidgets('the layers of its outline are let go once the side it '
        'takes its outline from is no longer built', (tester) async {
      final controller = controllerOn(4);
      await tester.pumpWidget(
        sheets(
          sheetCount: 5,
          controller: controller,
          layout: book,
          plainBacks: true,
        ),
      );
      final outline = outlineIn(tester);
      final mirror = outline.firstChild!;
      expect(find.text('Front 3', skipOffstage: false), findsOneWidget);

      controller.jumpToPage(0);
      await tester.pump();
      expect(find.text('Front 3', skipOffstage: false), findsNothing);
      expect(outline.debugDisposed, isTrue);
      expect(mirror.debugDisposed, isTrue);
    });

    testWidgets('from a side that holds a platform view, lets go of the '
        'layers its outline could not be painted in', (tester) async {
      final controller = controllerOn(1);
      await tester.pumpWidget(
        plainBacked(
          controller: controller,
          frontBuilder: (context, index) =>
              index == 0 ? const PlatformViewStandIn() : blockOf(index),
        ),
      );
      // The layer of the side that holds the platform view.
      Layer sideLayer() => tester
          .renderObject(
            find
                .ancestor(
                  of: find.byType(PlatformViewStandIn, skipOffstage: false),
                  matching: find.byType(RepaintBoundary, skipOffstage: false),
                )
                .first,
          )
          .debugLayer!;
      expect(sideLayer().parent, isNull);

      // Another sheet turns, and the view is painted each frame.
      controller.nextPage();
      await tester.pump();
      for (var frame = 0; frame < 3; frame++) {
        await tester.pump(const Duration(milliseconds: 100));
        expect(sideLayer().parent, isNull);
      }
    });

    testWidgets('a touch on it stops at it, short of the side it takes its '
        'outline from and of what lies behind the view', (tester) async {
      final taps = <Object>[];
      await tester.pumpWidget(
        Stack(
          textDirection: TextDirection.ltr,
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps.add('behind'),
              ),
            ),
            plainBacked(
              frontBuilder: (context, index) => GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps.add(index),
              ),
            ),
          ],
        ),
      );

      await tester.tapAt(nearTheLeft);
      expect(taps, isEmpty);
      await tester.tapAt(nearTheRight);
      expect(taps, [1]);
    });

    testWidgets('with preloadPages of 0, the side it takes its outline from '
        'is built all the same', (tester) async {
      await tester.pumpWidget(
        sheets(
          controller: controllerOn(1),
          layout: book,
          plainBacks: true,
          preloadPages: 0,
        ),
      );

      // The front of sheet 0, for its plain back, and the front of sheet 1.
      expect(created, unorderedEquals([0, 2]));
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
