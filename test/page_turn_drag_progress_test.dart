import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:page_turn_animation/page_turn_animation.dart';
import 'package:page_turn_animation/src/page_turn_painter.dart';

/// The share of a page length over which a drag spreads the page's lift, as
/// documented: 3%.
const _liftSpread = 0.03;

/// The most progress a drag moves through per page length of travel, as
/// documented: the whole turn per sixteenth of a page length.
const _mostPace = 16.0;

/// How near, in page lengths of travel, to where keeping the pressed spot
/// under the finger would rush the turn a drag may keep to the pace instead.
const _pacedReach = 0.02;

void main() {
  const pageLength = 600.0;

  for (final (completionAngle, curlIntensity, fingerStart) in [
    for (final angle in [180.0, 270.0, 360.0])
      for (final curl in [0.25, 1.0, 4.0])
        for (final finger in [0.0, 0.12, 0.3, 0.6, 0.85, 0.9])
          (angle, curl, finger),
  ]) {
    group('completion angle $completionAngle, curl intensity $curlIntensity, '
        'finger start $fingerStart', () {
      final style = PageTurnStyle(segments: 150, curlIntensity: curlIntensity);
      final drag = PageTurnDragProgress(
        pageLength: pageLength,
        style: style,
        completionAngle: completionAngle,
        fingerStart: fingerStart,
      );

      /// Where the pressed spot lies before the turn, in logical pixels from
      /// the hinge.
      final spotStart = (1 - fingerStart) * pageLength;

      /// Where the painter shows the pressed spot at progress [t], in logical
      /// pixels from the hinge.
      double spotAt(double t) =>
          PageTurnPainter.paperAlong(
            progress: t,
            paperPosition: 1 - fingerStart,
            pageLength: pageLength,
            style: style,
            completionAngle: completionAngle,
            fingerStart: fingerStart,
          ) *
          pageLength;

      test('finds where the pressed spot first reaches the hinge', () {
        expect(spotAt(drag.hingeProgress).abs(), lessThanOrEqualTo(0.1));
        for (var t = 0.0; t < drag.hingeProgress - 1e-3; t += 1e-3) {
          expect(spotAt(t), greaterThan(0));
        }
      });

      /// The travels, in whole logical pixels, at which keeping the pressed
      /// spot under the finger would move through the turn faster than half
      /// the most pace, from a scan of where the painter first shows the spot
      /// at each travel.
      late final rushed = () {
        const scan = 2000;
        final progress = <double>[], reached = <double>[];
        var nearest = spotStart;
        for (var j = 0; j <= scan; j++) {
          progress.add(drag.hingeProgress * j / scan);
          nearest = math.min(nearest, spotAt(progress.last));
          reached.add(spotStart - nearest);
        }
        double following(double travel) {
          var j = 1;
          while (j < scan && reached[j] < travel) {
            j++;
          }
          final (a, b) = (reached[j - 1], reached[j]);
          return progress[j - 1] +
              (progress[j] - progress[j - 1]) * (travel - a) / (b - a);
        }

        return [
          for (var travel = 1.0; travel < spotStart - 1; travel++)
            if ((following(travel + 1) - following(travel - 1)) * pageLength >
                _mostPace)
              travel,
        ];
      }();

      bool nearRushed(double travel) => rushed.any(
        (rush) => (rush - travel).abs() <= _pacedReach * pageLength,
      );

      test('keeps the pressed spot under the finger up to the hinge, away '
          'from where that would rush the turn', () {
        var progress = 0.0;
        for (
          var travel = _liftSpread * pageLength;
          travel < spotStart;
          travel += 1
        ) {
          progress = drag.progressFor(travel, current: progress);
          if (nearRushed(travel)) continue;
          expect(spotAt(progress), closeTo(spotStart - travel, 0.1));
        }
      });

      test('never moves through the turn faster than the most pace', () {
        // Each progress the search finds puts the spot within a tenth of a
        // logical pixel of the finger.
        const step = 2.0;
        var progress = 0.0;
        for (
          var travel = step;
          travel <= spotStart + pageLength;
          travel += step
        ) {
          final next = drag.progressFor(travel, current: progress);
          expect(
            next - progress,
            lessThanOrEqualTo(_mostPace * (step + 0.2) / pageLength),
            reason: 'at $travel',
          );
          progress = next;
        }
      });

      test('keeps the pressed spot within half a percent of a page length of '
          'the finger past the lift', () {
        var progress = 0.0;
        for (
          var travel = _liftSpread * pageLength;
          travel < spotStart;
          travel += 1
        ) {
          progress = drag.progressFor(travel, current: progress);
          expect(
            spotAt(progress),
            closeTo(spotStart - travel, 0.005 * pageLength),
          );
        }
      });

      test('finds the same progress from any current progress', () {
        for (var travel = 1.0; travel < spotStart; travel += 7) {
          final spots = [
            for (final current in [0.0, 0.5, 1.0])
              spotAt(drag.progressFor(travel, current: current)),
          ];
          expect(
            spots.reduce(math.max) - spots.reduce(math.min),
            lessThan(0.2),
          );
        }
      });

      test('spreads the lift over the start of the drag, where nothing near '
          'it would rush the turn', () {
        const spread = _liftSpread * pageLength;
        if (nearRushed(spread)) return;
        final atEnd = drag.progressFor(spread);
        expect(drag.progressFor(spread / 2), closeTo(atEnd / 2, 1e-12));
        expect(spotAt(atEnd), closeTo(spotStart - spread, 0.1));
      });

      test('rises from 0 to 1 by a page length past the hinge, never going '
          'back', () {
        expect(drag.progressFor(-10), 0);
        expect(drag.progressFor(0), 0);
        var progress = 0.0;
        for (var travel = 1.0; travel <= spotStart + pageLength; travel += 1) {
          final next = drag.progressFor(travel, current: progress);
          expect(next, greaterThanOrEqualTo(progress));
          progress = next;
        }
        expect(drag.progressFor(spotStart), drag.hingeProgress);
        expect(progress, closeTo(1, 1e-12));
        expect(drag.progressFor(spotStart + 2 * pageLength), closeTo(1, 1e-12));
      });

      test('goes on past the hinge at the rate it reached it', () {
        // The progress one page length of travel gives as the painter moves
        // the pressed spot into the hinge: finite, as the spot reaches the
        // hinge moving toward it at these settings.
        const dt = 1e-4;
        final arriving =
            2 *
            dt *
            pageLength /
            (spotAt(drag.hingeProgress - dt) - spotAt(drag.hingeProgress + dt));

        // The rate at the hinge from two steps either side of it: exact past
        // the hinge, where the progress is quadratic in the travel.
        const step = 0.01;
        double rate(double sign) {
          double gained(double along) =>
              (drag.progressFor(spotStart + sign * along * pageLength) -
                      drag.hingeProgress)
                  .abs();
          return (4 * gained(step) - gained(2 * step)) / (2 * step);
        }

        expect(rate(1), closeTo(arriving, 1e-3 * arriving));
        // Before the hinge the progress comes from the search, each to within
        // a tenth of a logical pixel: on this page that alone can move the
        // estimate by up to 6.7%, and the spot's speed changes a little over
        // the last two steps.
        expect(rate(-1), closeTo(arriving, 0.1 * arriving));
      });
    });
  }

  test('finds where the pressed spot first reaches the hinge across the '
      'completion angles, finger starts and curl intensities, where it stays '
      'past the hinge for at least two steps of the search', () {
    // The search steps through the turn a thirty-second of its progress at a
    // time; a fine scan finds the first crossing and how long the pressed spot
    // stays past the hinge. The drag progress relies on both across these
    // settings: the spot reaches the hinge (hingeProgress is 1 only where it
    // does not), and once past it stays past for more than a step of the
    // search.
    const pageLength = 600.0, scan = 1000, searchStep = 1 / 32;
    for (final completionAngle in const [
      180.0,
      210.0,
      240.0,
      270.0,
      300.0,
      330.0,
      360.0,
    ]) {
      for (final curlIntensity in const [0.01, 0.25, 1.0, 4.0, 100.0]) {
        for (final fingerStart in [for (var k = 0; k <= 9; k++) k / 10]) {
          final reason =
              'angle $completionAngle curl $curlIntensity finger $fingerStart';
          final style = PageTurnStyle(
            segments: 100,
            curlIntensity: curlIntensity,
          );
          double spotAt(double t) =>
              PageTurnPainter.paperAlong(
                progress: t,
                paperPosition: 1 - fingerStart,
                pageLength: pageLength,
                style: style,
                completionAngle: completionAngle,
                fingerStart: fingerStart,
              ) *
              pageLength;
          final drag = PageTurnDragProgress(
            pageLength: pageLength,
            style: style,
            completionAngle: completionAngle,
            fingerStart: fingerStart,
          );
          double? first, leaves;
          for (var j = 1; j <= scan && leaves == null; j++) {
            final spot = spotAt(j / scan);
            if (first == null && spot <= 0) first = j / scan;
            if (first != null && spot > 0) leaves = j / scan;
          }
          expect(first, isNotNull, reason: reason);
          expect(
            drag.hingeProgress,
            inInclusiveRange(first! - 2 / scan, first),
            reason: reason,
          );
          expect(
            spotAt(drag.hingeProgress).abs(),
            lessThanOrEqualTo(0.1),
            reason: reason,
          );
          expect(
            (leaves ?? 1) - first,
            greaterThanOrEqualTo(2 * searchStep),
            reason: reason,
          );
        }
      }
    }
  });

  test('leads the finger into a stretch it keeps to the most pace and trails '
      'it out, where the page swings up', () {
    // Gripped 12% in from the free edge, the pressed spot stops moving across
    // the screen as the page swings up, just past the lift's spread.
    const fingerStart = 0.12, spotStart = (1 - fingerStart) * pageLength;
    final drag = PageTurnDragProgress(
      pageLength: pageLength,
      fingerStart: fingerStart,
    );
    double? ahead, behind;
    var progress = 0.0;
    for (
      var travel = _liftSpread * pageLength;
      travel < spotStart;
      travel += 0.5
    ) {
      progress = drag.progressFor(travel, current: progress);
      final off =
          PageTurnPainter.paperAlong(
                progress: progress,
                paperPosition: 1 - fingerStart,
                pageLength: pageLength,
                style: const PageTurnStyle(),
                completionAngle: PageTurnInputs.standardCompletionAngle,
                fingerStart: fingerStart,
              ) *
              pageLength -
          (spotStart - travel);
      if (off < -0.5) ahead ??= travel;
      if (off > 0.5) behind ??= travel;
    }
    expect(ahead, isNotNull);
    expect(behind, greaterThan(ahead!));
  });

  group('a drag that leans the turn toward the pull', () {
    final drag = PageTurnDragProgress(pageLength: pageLength, fingerStart: 0.3);

    /// The move on screen that goes [toward] logical pixels toward the hinge
    /// of [edge] and [along] along it, toward its far end: down for a left or
    /// right hinge and right for a top or bottom one.
    Offset moveOn(PageTurnEdge edge, double toward, double along) {
      final alongPage = edge.requiresCoordinateFlip ? toward : -toward;
      return edge.isVerticalAxis
          ? Offset(along, alongPage)
          : Offset(alongPage, along);
    }

    test('leans as the pull does and turns as far as the travel along it, on '
        'every edge', () {
      for (final edge in PageTurnEdge.values) {
        for (final (toward, along) in const [
          (120.0, 0.0),
          (120.0, 50.0),
          (120.0, -50.0),
          (30.0, 200.0),
          (0.0, 80.0),
          (0.0, -80.0),
        ]) {
          final (:progress, :leanAngle) = drag.follow(
            moveOn(edge, toward, along),
            edge: edge,
          );
          final reason = '$edge, $toward toward and $along along';
          expect(
            leanAngle,
            closeTo(math.atan2(along, toward) * 180 / math.pi, 1e-12),
            reason: reason,
          );
          expect(
            progress,
            drag.progressFor(math.sqrt(toward * toward + along * along)),
            reason: reason,
          );
        }
      }
    });

    test('counts a move away from the hinge as none toward it', () {
      for (final edge in PageTurnEdge.values) {
        final away = drag.follow(moveOn(edge, -60, 0), edge: edge);
        expect(away.leanAngle, 0, reason: '$edge');
        expect(away.progress, 0, reason: '$edge');
        final aside = drag.follow(moveOn(edge, -60, 40), edge: edge);
        expect(aside.leanAngle, 90, reason: '$edge');
        expect(aside.progress, drag.progressFor(40), reason: '$edge');
      }
    });

    test(
      'gives a lean angle the page accepts, straight along the hinge too',
      () {
        for (final edge in PageTurnEdge.values) {
          for (final along in const [1e-300, 0.1, 37.0, 1e300, -1e300]) {
            final (progress: _, :leanAngle) = drag.follow(
              moveOn(edge, 0, along),
              edge: edge,
            );
            expect(
              PageTurnInputs.isValidLeanAngle(leanAngle),
              isTrue,
              reason: '$edge, $along along: $leanAngle',
            );
          }
        }
      },
    );

    test('lets the lean ease to 0 in step with the progress as the turn '
        'settles, completing or falling back', () {
      double settling(double releasedAt, double settlesAt, double progress) =>
          PageTurnDragProgress.settlingLean(
            leanAngle: 40,
            releasedAt: releasedAt,
            settlesAt: settlesAt,
            progress: progress,
          );
      expect(settling(0.6, 1, 0.6), 40);
      expect(settling(0.6, 1, 0.8), closeTo(20, 1e-12));
      expect(settling(0.6, 1, 1), 0);
      expect(settling(0.4, 0, 0.4), 40);
      expect(settling(0.4, 0, 0.1), closeTo(10, 1e-12));
      expect(settling(0.4, 0, 0), 0);
      // Never past the lean it was let go with, nor past 0.
      expect(settling(0.6, 1, 0.5), 40);
      expect(settling(0.4, 0, -0.1), 0);
      // Let go where it settles, it is straight.
      expect(settling(1, 1, 1), 0);
    });
  });

  test('turns a page however short: the progress runs from 0 to 1 and never '
      'falls as the finger travels', () {
    for (final length in [0.01, 1.0, 3.0, 10.0]) {
      for (final fingerStart in [0.0, 0.5, 0.9]) {
        final drag = PageTurnDragProgress(
          pageLength: length,
          fingerStart: fingerStart,
        );
        var last = 0.0;
        for (var i = 0; i <= 200; i++) {
          final progress = drag.progressFor(i / 100 * length, current: last);
          expect(progress, inInclusiveRange(last, 1), reason: '$length, $i');
          last = progress;
        }
        expect(last, closeTo(1, 1e-12), reason: '$length');
      }
    }
  });

  test('rejects a page length that is not positive and finite', () {
    for (final length in [0.0, -1.0, double.nan, double.infinity]) {
      expect(
        () => PageTurnDragProgress(pageLength: length),
        throwsArgumentError,
      );
    }
  });

  test('rejects a completion angle or finger start out of range', () {
    expect(
      () => PageTurnDragProgress(pageLength: pageLength, completionAngle: 90),
      throwsArgumentError,
    );
    expect(
      () => PageTurnDragProgress(pageLength: pageLength, fingerStart: 1),
      throwsArgumentError,
    );
  });
}
