import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:page_turn_animation/page_turn_animation.dart';
import 'package:page_turn_animation/src/page_turn_painter.dart';

import 'colors.dart';
import 'drawing_support.dart';

void main() {
  late ui.Image image;

  setUpAll(() async => image = await plainImage(Colors.blue));

  tearDownAll(() => image.dispose());

  /// Whether the painter draws any of the paper of a 300 by 400 page hinged
  /// at the top, at [progress] of a turn in [direction] with the turn's
  /// completion angle, finger start and segments, pulled at [leanAngle] and
  /// held at [fingerAcross]: the paper is drawn as vertices, and the page's
  /// shadow on the surfaces under it as a path.
  bool draws(
    double progress,
    PageTurnDirection direction,
    (double, double, int) turn, {
    double leanAngle = 0,
    double fingerAcross = PageTurnInputs.standardFingerAcross,
  }) {
    final (completionAngle, fingerStart, segments) = turn;
    final canvas = TestRecordingCanvas();
    final style = PageTurnStyle(segments: segments);
    PageTurnPainter(
      image: image,
      progress: progress,
      direction: direction,
      edge: PageTurnEdge.top,
      completionAngle: completionAngle,
      fingerStart: fingerStart,
      fingerAcross: fingerAcross,
      leanAngle: leanAngle,
      style: style,
      shadowBlurs: PageTurnShadowBlurs(style),
    ).paint(canvas, const Size(300, 400));
    return canvas.invocations.any(
      (call) => call.invocation.memberName == #drawVertices,
    );
  }

  /// Progress through a turn, every two-hundredth from 0 to 1.
  final steps = [for (var k = 0; k <= 200; k++) k / 200];

  /// Expects the page of [turn], pulled at [leanAngle] and held at
  /// [fingerAcross], in sight at every step of the turn but its end, and a
  /// thousandth short of it, and a backward one at every step but its start;
  /// and nothing of it in sight at the end, or at a backward one's start.
  void expectGoesOutOfSightAtItsEnd(
    (double, double, int) turn, {
    double leanAngle = 0,
    double fingerAcross = PageTurnInputs.standardFingerAcross,
  }) {
    final which = '$turn at lean $leanAngle held at $fingerAcross';
    bool drawn(double progress, PageTurnDirection direction) => draws(
      progress,
      direction,
      turn,
      leanAngle: leanAngle,
      fingerAcross: fingerAcross,
    );
    for (final progress in [...steps.where((p) => p < 1), 1 - 1e-3]) {
      expect(
        drawn(progress, PageTurnDirection.forward),
        isTrue,
        reason: 'forward $which at $progress',
      );
      expect(
        drawn(1 - progress, PageTurnDirection.backward),
        isTrue,
        reason: 'backward $which at ${1 - progress}',
      );
    }
    expect(drawn(1, PageTurnDirection.forward), isFalse, reason: which);
    expect(drawn(0, PageTurnDirection.backward), isFalse, reason: which);
  }

  test('a turn whose page lands behind the stack shows the page at every '
      'progress but its end, and a backward one at every progress but its '
      'start', () {
    // The turns vary the completion angle, finger start and segments; at 263°
    // the page lands just past where the surface it lands on is seen. The page
    // goes out of sight within a ten-thousandth of the turn of progress 1, so
    // a thousandth short of it the page is in sight.
    const turns = [
      (360.0, 0.0, 100),
      (360.0, 0.5, 100),
      (360.0, 0.5, 5),
      (300.0, 0.5, 5),
      (270.0, 0.0, 100),
      (263.0, 0.0, 100),
      (263.0, 0.5, 12),
    ];
    for (final turn in turns) {
      expectGoesOutOfSightAtItsEnd(turn);
    }
  });

  test('a leaned turn whose page lands behind the stack goes out of sight as '
      'a straight one does: at every progress but its end the page shows, '
      'and a backward one\'s at every progress but its start', () {
    // Its lean eases out over the end of the turn, so it ends straight.
    for (final turn in const [(360.0, 0.3, 100), (330.0, 0.3, 50)]) {
      for (final leanAngle in const [-60.0, 25.0]) {
        for (final fingerAcross in const [0.0, 1.0]) {
          expectGoesOutOfSightAtItsEnd(
            turn,
            leanAngle: leanAngle,
            fingerAcross: fingerAcross,
          );
        }
      }
    }
  });

  test('a turn whose page lands in sight shows the page at every progress', () {
    for (final completionAngle in [180.0, 225.0, 262.0]) {
      final turn = (completionAngle, 0.0, 100);
      for (final progress in steps) {
        expect(
          draws(progress, PageTurnDirection.forward, turn),
          isTrue,
          reason: 'forward $turn at $progress',
        );
        expect(
          draws(progress, PageTurnDirection.backward, turn),
          isTrue,
          reason: 'backward $turn at $progress',
        );
      }
    }
  });

  test('turns with different settings painted in turn each end as their own '
      'page goes out of sight', () {
    // Ten finger starts, each going out of sight at its own progress, painted
    // in turn twice over.
    final turns = [for (var k = 0; k < 10; k++) (360.0, k / 10 * 0.9, 100)];
    for (var round = 0; round < 2; round++) {
      for (final turn in turns) {
        expect(
          draws(1 - 1e-3, PageTurnDirection.forward, turn),
          isTrue,
          reason: 'round $round, $turn',
        );
        expect(
          draws(1, PageTurnDirection.forward, turn),
          isFalse,
          reason: 'round $round, $turn',
        );
      }
    }
  });
}
