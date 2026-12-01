import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:page_turn_animation/page_turn_animation.dart';
import 'package:page_turn_animation/src/view/page_turn_drag_turn.dart';

void main() {
  // The page is hinged at its left: 800 long from the hinge to its free
  // edge, and 600 across.
  const size = Size(800, 600);

  /// The turn of a drag that grips the page at [grip]: toward the hinge, or
  /// away from it, holding the free edge within [freeEdgeGrip] of it.
  PageTurnDragTurn begin(
    Offset grip, {
    bool towardHinge = true,
    double freeEdgeGrip = 0,
  }) => PageTurnDragTurn.begin(
    edge: PageTurnEdge.left,
    towardHinge: towardHinge,
    completionAngle: PageTurnInputs.standardCompletionAngle,
    page: Offset.zero & size,
    grip: grip,
    style: const PageTurnStyle(),
    freeEdgeGrip: freeEdgeGrip,
  );

  /// The turn of a drag that holds the paper in the middle of the page.
  PageTurnDragTurn heldInTheMiddle() => begin(const Offset(400, 300));

  /// Moves the finger of [drag] by [step], [times] over, on a page of
  /// [size] turned with [style] by a drag with [settings], and gives the
  /// turn after the last move.
  ({double progress, double leanAngle}) move(
    PageTurnDragTurn drag,
    Offset step, {
    int times = 1,
    Size size = size,
    PageTurnStyle style = const PageTurnStyle(),
    PageTurnDrag settings = const PageTurnDrag(),
  }) {
    late ({double progress, double leanAngle}) turn;
    for (var moved = 0; moved < times; moved++) {
      turn = drag.move(step, size, settings, style);
    }
    return turn;
  }

  test('a drag goes away from the hinge only if its first move goes further '
      'away from it than along it', () {
    bool goesAway(Offset first) =>
        PageTurnDragTurn.goesAwayFrom(PageTurnEdge.left, first);

    expect(goesAway(const Offset(11, 10)), isTrue);
    expect(goesAway(const Offset(10, 10)), isFalse);
    expect(goesAway(const Offset(-11, 10)), isFalse);
  });

  test('a drag through the drag box leaves out travel back past the start of '
      'the box, so the page follows the finger as soon as it comes on', () {
    final drag = begin(const Offset(100, 300), towardHinge: false);

    expect(move(drag, const Offset(-50, 0)).progress, 0);
    // The box is 0.7 of the page's 800: 56 is a tenth of the way through.
    expect(move(drag, const Offset(56, 0)).progress, moreOrLessEquals(0.1));
  });

  group('the grip of a drag that holds the paper', () {
    test('keeps its place across a lifted page when the finger moves further '
        'from the hinge', () {
      final drag = heldInTheMiddle();

      final lifted = move(drag, const Offset(0, 20), times: 10);
      final further = move(drag, const Offset(1, 0));

      expect(lifted.progress, greaterThan(0.4));
      // The grip is 1 further from the hinge, which draws the same pull a
      // little differently.
      expect(further.progress, closeTo(lifted.progress, 0.01));
      expect(further.leanAngle, closeTo(lifted.leanAngle, 0.5));
      expect(drag.fingerStart, moreOrLessEquals(1 - 401 / 800));
      expect(drag.fingerAcross, 0.5);
    });

    test('moves out with the finger under a lifted page, so the page turns '
        'further as soon as the finger comes back toward the hinge', () {
      final drag = heldInTheMiddle();

      move(drag, const Offset(-10, 5), times: 10);
      final pushedOut = move(drag, const Offset(10, 0), times: 25);
      final comingBack = move(drag, const Offset(-10, 0));

      expect(pushedOut.progress, greaterThan(0));
      expect(comingBack.progress, greaterThan(pushedOut.progress));
      expect(comingBack.leanAngle, lessThan(pushedOut.leanAngle));
    });

    test('is at the free edge for a drag accepted past it, where the page '
        'lies flat until the finger is over it', () {
      final drag = begin(const Offset(808, 300));
      expect(drag.fingerStart, 0);

      expect(move(drag, const Offset(-8, 0)).progress, 0);
      expect(move(drag, const Offset(-80, 0)).progress, greaterThan(0));
    });

    test('moves across a page that lies flat with the finger, so the turn '
        'starts straight from where the finger starts toward the hinge', () {
      final drag = heldInTheMiddle();

      final flat = move(drag, const Offset(10, 5), times: 10);
      final pulled = move(drag, const Offset(-10, 0), times: 10);

      expect(flat.progress, 0);
      expect(drag.fingerStart, moreOrLessEquals(1 - 500 / 800));
      expect(drag.fingerAcross, moreOrLessEquals(350 / 600));
      expect(pulled.progress, greaterThan(0));
      expect(pulled.leanAngle, PageTurnInputs.standardLeanAngle);
    });

    test('moves across the page with the finger again once the page is '
        'pushed flat', () {
      final drag = heldInTheMiddle();

      final lifted = move(drag, const Offset(-10, 0), times: 10);
      final flat = move(drag, const Offset(10, 0), times: 15);
      move(drag, const Offset(10, 60));

      expect(lifted.progress, greaterThan(0));
      expect(flat.progress, 0);
      expect(drag.fingerAcross, moreOrLessEquals(360 / 600));
    });

    test('stays on the page under a finger that slides off its side', () {
      final drag = heldInTheMiddle();

      expect(move(drag, const Offset(10, -400)).progress, 0);
      expect(drag.fingerAcross, 0);
    });

    test('stops at the free edge under a finger that goes out past it, which '
        'pulls a lifted page no further', () {
      final drag = begin(const Offset(700, 300));

      move(drag, const Offset(0, 30));
      final past = move(drag, const Offset(400, 0));

      expect(drag.fingerStart, 0);
      expect(past.progress, greaterThan(0));
      // The pull is the 30 along the hinge alone, short of the threshold.
      expect(drag.hasComeFarEnough(size, const PageTurnDrag()), isFalse);
    });
  });

  group(
    'a drag that holds the paper turns its page alike over each hinge:',
    () {
      // A page 800 long from its hinge and 600 across, gripped 700 from the
      // hinge and 150 across from the hinge's start, then pulled 200 toward
      // the hinge and 80 along it. For each hinge: the page, where it is
      // gripped, and a move of 1 toward the hinge and of 1 along it toward its
      // far end, on screen.
      for (final (edge, page, grip, toward, alongHinge) in const [
        (
          PageTurnEdge.left,
          Size(800, 600),
          Offset(700, 150),
          Offset(-1, 0),
          Offset(0, 1),
        ),
        (
          PageTurnEdge.right,
          Size(800, 600),
          Offset(100, 150),
          Offset(1, 0),
          Offset(0, 1),
        ),
        (
          PageTurnEdge.top,
          Size(600, 800),
          Offset(150, 700),
          Offset(0, -1),
          Offset(1, 0),
        ),
        (
          PageTurnEdge.bottom,
          Size(600, 800),
          Offset(150, 100),
          Offset(0, 1),
          Offset(1, 0),
        ),
      ]) {
        test('the ${edge.name}', () {
          ({double progress, double leanAngle}) pulled(
            PageTurnDragTurn drag,
            double along,
          ) => drag.move(
            toward * 200 + alongHinge * along,
            page,
            const PageTurnDrag(),
            const PageTurnStyle(),
          );
          PageTurnDragTurn held() => PageTurnDragTurn.begin(
            edge: edge,
            towardHinge: true,
            completionAngle: PageTurnInputs.standardCompletionAngle,
            page: Offset.zero & page,
            grip: grip,
            style: const PageTurnStyle(),
            freeEdgeGrip: 0,
          );

          final drag = held();
          final turn = pulled(drag, 80);

          expect(drag.fingerStart, moreOrLessEquals(1 - 700 / 800));
          expect(drag.fingerAcross, moreOrLessEquals(150 / 600));
          // The pull slants by the angle whose tangent is 80 over 200.
          expect(turn.leanAngle, closeTo(21.801, 0.001));
          expect(pulled(held(), -80).leanAngle, closeTo(-21.801, 0.001));
          // The engine's own mapping of a pull of that length, held there.
          expect(
            turn.progress,
            closeTo(
              PageTurnDragProgress(
                pageLength: 800,
                style: const PageTurnStyle(),
                completionAngle: PageTurnInputs.standardCompletionAngle,
                fingerStart: 1 - 700 / 800,
              ).progressFor(math.sqrt(200 * 200 + 80 * 80)),
              1e-9,
            ),
          );
        });
      }
    },
  );

  group('the lean of a drag that holds the paper', () {
    // Held 700 from the hinge, the paper moves as fast as the finger.
    const grip = Offset(700, 300);

    test('is the slant of the pull, as far as 90 for a pull along the hinge, '
        'left to the drag\'s own settings', () {
      expect(
        move(begin(grip), const Offset(-100, 100)).leanAngle,
        moreOrLessEquals(45),
      );
      expect(move(begin(grip), const Offset(0, 100)).leanAngle, 90);
      expect(move(begin(grip), const Offset(0, -100)).leanAngle, -90);
    });

    test('leaves out a move away from the hinge past the free edge, within '
        'the drag\'s limit too', () {
      const limited = PageTurnDrag(maxLeanAngle: 30);
      // Held at the free edge, the finger goes 100 further from the hinge,
      // and 200 down.
      final past = move(
        begin(const Offset(790, 300)),
        const Offset(110, 200),
        settings: limited,
      );

      expect(
        past,
        move(
          begin(const Offset(790, 300)),
          const Offset(10, 200),
          settings: limited,
        ),
      );
    });

    test('is the slant of a pull within the drag\'s limit', () {
      const pull = Offset(-100, 30);

      expect(
        move(begin(grip), pull, settings: const PageTurnDrag(maxLeanAngle: 30)),
        move(begin(grip), pull),
      );
    });

    test('stops at the drag\'s limit, where the page turns by the part of '
        'the pull along that lean', () {
      const limited = PageTurnDrag(maxLeanAngle: 30);
      // A pull of 200 at a slant of 60 degrees goes 200 times the cosine of
      // 30 degrees along a lean of 30: as far as a pull of that length at a
      // slant of 30, which is 150 toward the hinge and 86.6 along it.
      final atTheLimit = move(
        begin(grip),
        Offset(-150, 150 * math.tan(math.pi / 6)),
      );

      for (final side in [1.0, -1.0]) {
        final steeper = move(
          begin(grip),
          Offset(-100, side * 100 * math.tan(math.pi / 3)),
          settings: limited,
        );

        expect(steeper.leanAngle, closeTo(side * 30, 1e-9));
        expect(steeper.progress, closeTo(atTheLimit.progress, 1e-9));
      }
      expect(atTheLimit.leanAngle, closeTo(30, 1e-9));
      expect(atTheLimit.progress, greaterThan(0.1));
    });

    test('is none at a limit of 0, where the page turns by the part of the '
        'pull toward the hinge alone', () {
      const straight = PageTurnDrag(maxLeanAngle: 0);
      final drag = begin(grip);

      final pulled = move(drag, const Offset(-100, 300), settings: straight);

      expect(pulled.leanAngle, 0);
      expect(
        pulled.progress,
        move(begin(grip), const Offset(-100, 0)).progress,
      );
      // 100 toward the hinge is short of the progress threshold, 0.3 of the
      // grip's 700, which the whole length of the pull is past.
      expect(drag.hasComeFarEnough(size, straight), isFalse);
      expect(drag.hasComeFarEnough(size, const PageTurnDrag()), isTrue);
      expect(
        move(begin(grip), const Offset(0, 300), settings: straight).progress,
        0,
      );
    });
  });

  group('a drag gripped within the free-edge grip', () {
    // Gripped 700 from the hinge, the finger is 100 short of the free edge.
    const grip = Offset(700, 300);
    const settings = PageTurnDrag(freeEdgeGrip: 0.2);

    /// The turn of a drag gripped at the free edge, pulled by [by]: the free
    /// edge under the finger.
    ({double progress, double leanAngle}) heldAtTheEdge(Offset by) =>
        move(begin(const Offset(800, 300)), by);

    test('holds the free edge; one gripped further in holds the paper under '
        'the finger', () {
      expect(begin(grip, freeEdgeGrip: 0.2).fingerStart, 0);
      expect(
        begin(const Offset(600, 300), freeEdgeGrip: 0.2).fingerStart,
        moreOrLessEquals(1 - 600 / 800),
      );
    });

    test('at the default of 0, holds the paper under the finger however near '
        'the free edge', () {
      expect(
        begin(const Offset(799, 300)).fingerStart,
        moreOrLessEquals(1 / 800),
      );
    });

    test('moves the free edge at the speed-up limit at first, slowing evenly '
        'to the finger\'s speed as it comes under the finger, and with the '
        'finger from there', () {
      // At twice the finger's speed, the free edge gains its 100 over the
      // finger's first 200: 100 × (1 − (1 − travel / 200)²).
      expect(
        move(
          begin(grip, freeEdgeGrip: 0.2),
          const Offset(-1, 0),
          settings: settings,
        ).progress,
        moreOrLessEquals(heldAtTheEdge(const Offset(-1.9975, 0)).progress),
      );

      final drag = begin(grip, freeEdgeGrip: 0.2);
      expect(
        move(drag, const Offset(-60, 0), settings: settings).progress,
        moreOrLessEquals(heldAtTheEdge(const Offset(-111, 0)).progress),
      );
      expect(
        move(drag, const Offset(-90, 0), settings: settings).progress,
        closeTo(heldAtTheEdge(const Offset(-243.75, 0)).progress, 1e-4),
      );
      // Past 200 the free edge is under the finger: 100 + 250.
      expect(
        move(drag, const Offset(-100, 0), settings: settings).progress,
        closeTo(heldAtTheEdge(const Offset(-350, 0)).progress, 1e-4),
      );
    });

    test('with no speed-up limit, has the free edge under the finger from '
        'its first move', () {
      final drag = begin(grip, freeEdgeGrip: 0.2);

      expect(
        move(
          drag,
          const Offset(-1, 0),
          settings: settings.copyWith(maxSpeedUp: double.infinity),
        ).progress,
        moreOrLessEquals(heldAtTheEdge(const Offset(-101, 0)).progress),
      );
    });

    test('gains on the finger only toward the hinge, so a pull at a slant '
        'leans the page as the free edge is pulled', () {
      final drag = begin(grip, freeEdgeGrip: 0.2);

      final turn = move(drag, const Offset(-150, 80), settings: settings);
      final atTheEdge = heldAtTheEdge(const Offset(-243.75, 80));

      expect(turn.progress, moreOrLessEquals(atTheEdge.progress));
      expect(turn.leanAngle, moreOrLessEquals(atTheEdge.leanAngle));
    });

    test('of a page that has lifted, goes on holding the paper under the '
        'grip, not the free edge, as the grip moves out into the share', () {
      // Gripped 500 from the hinge, short of the share, the page lifts at a
      // slant; the finger then goes back out to 650, within the share.
      final drag = begin(const Offset(500, 300), freeEdgeGrip: 0.2);
      move(drag, const Offset(-60, 40), settings: settings);
      move(drag, const Offset(210, 0), settings: settings);

      expect(drag.fingerStart, moreOrLessEquals(1 - 650 / 800));
    });

    test('takes the drag\'s share while the page lies flat, and keeps its '
        'grip once the page has lifted', () {
      // Begun with no share, the first move takes the drag's.
      final drag = begin(grip);
      move(drag, const Offset(-60, 0), settings: settings);
      expect(drag.fingerStart, 0);

      // Lifted, it goes on holding the free edge under a share of 0.
      final lifted = move(drag, const Offset(-90, 0));
      expect(drag.fingerStart, 0);
      expect(
        lifted.progress,
        closeTo(heldAtTheEdge(const Offset(-243.75, 0)).progress, 1e-4),
      );
    });
  });

  group('the turn of a drag that holds the paper', () {
    test('is the turn from where the grip is, once the grip has moved '
        'out', () {
      final drag = heldInTheMiddle();

      move(drag, const Offset(-10, 0), times: 10);
      move(drag, const Offset(10, 0), times: 30);
      final pulled = move(drag, const Offset(-10, 0), times: 10);

      // The grip is 600 from the hinge, and the finger 100 nearer.
      final fromThere = begin(const Offset(600, 300));
      expect(drag.fingerStart, moreOrLessEquals(fromThere.fingerStart));
      expect(
        pulled.progress,
        moreOrLessEquals(
          move(fromThere, const Offset(-10, 0), times: 10).progress,
        ),
      );
    });

    test('stays as it is when the page changes size under the finger', () {
      final drag = begin(const Offset(700, 300));

      final pulled = move(drag, const Offset(-10, 0), times: 10);
      final resized = move(drag, Offset.zero, size: const Size(400, 600));

      expect(pulled.progress, greaterThan(0.4));
      expect(resized.progress, closeTo(pulled.progress, 1e-6));
    });

    test('follows the style each move is made with', () {
      const loose = PageTurnStyle(curlIntensity: 0.3);
      const step = Offset(-20, 0);
      ({double progress, double leanAngle}) pulledWith(
        PageTurnStyle first,
        PageTurnStyle last,
      ) {
        final drag = begin(const Offset(700, 300));
        move(drag, step, times: 19, style: first);
        return move(drag, step, style: last);
      }

      final restyled = pulledWith(const PageTurnStyle(), loose);

      expect(
        restyled.progress,
        closeTo(pulledWith(loose, loose).progress, 0.0002),
      );
      expect(
        restyled.progress,
        isNot(
          closeTo(
            pulledWith(const PageTurnStyle(), const PageTurnStyle()).progress,
            0.002,
          ),
        ),
      );
    });
  });
}
