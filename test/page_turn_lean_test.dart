import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:page_turn_animation/src/page_turn_lean.dart';
import 'package:page_turn_animation/src/page_turn_painter.dart';

void main() {
  const width = 1.4;
  const strips = 100;

  ({Float64List y, Float64List z, Float64List directions}) ends(
    double t,
    double fingerStart,
  ) => PageTurnPainter.stripEnds(
    t: t,
    curlIntensity: 1,
    completionAngle: 180,
    fingerStart: fingerStart,
    strips: strips,
  );

  LeanSlices slices(
    double leanAngle,
    double t,
    double fingerStart, {
    double fingerAcross = 0,
  }) => LeanSlices(
    leanAngle: leanAngle,
    fingerAcross: fingerAcross,
    fingerStart: fingerStart,
    directions: ends(t, fingerStart).directions,
    width: width,
  );

  double distance((double, double, double) p, (double, double, double) q) {
    final dx = p.$1 - q.$1, dy = p.$2 - q.$2, dz = p.$3 - q.$3;
    return math.sqrt(dx * dx + dy * dy + dz * dz);
  }

  const angles = [17.0, 23.0, 45.0, 69.0, 86.0, 90.0];
  const progresses = [0.15, 0.4, 0.6, 0.85];
  const fingerStarts = [0.0, 0.3, 0.6];
  const fingerAcrosses = [0.0, 0.35, 1.0];

  test('with no angle it is the side view along the whole hinge', () {
    for (final t in progresses) {
      for (final fingerStart in fingerStarts) {
        final e = ends(t, fingerStart);
        final f = slices(0, t, fingerStart, fingerAcross: 0.5);
        for (final across in [0.0, 0.6, width]) {
          for (var i = 0; i <= strips; i++) {
            final p = f.position(across, i / strips);
            expect(p.$1, closeTo(across, 1e-9));
            expect(p.$2, closeTo(e.y[i], 1e-9));
            expect(p.$3, closeTo(e.z[i], 1e-9));
          }
        }
      }
    }
  });

  test('the hinge stays put', () {
    for (final angle in angles) {
      for (final t in progresses) {
        for (final fingerAcross in fingerAcrosses) {
          final f = slices(angle, t, 0.3, fingerAcross: fingerAcross);
          for (var a = 0.0; a <= width; a += 0.1) {
            final p = f.position(a, 0);
            expect(p.$1, closeTo(a, 1e-9));
            expect(p.$2, closeTo(0, 1e-9));
            expect(p.$3, closeTo(0, 1e-9));
          }
        }
      }
    }
  });

  test('the page starts flat on the stack at any angle', () {
    for (final angle in angles) {
      for (final fingerStart in fingerStarts) {
        final f = slices(angle, 0, fingerStart, fingerAcross: 0.35);
        for (var a = 0.0; a <= width; a += 0.2) {
          for (var along = 0.0; along <= 1; along += 0.1) {
            final p = f.position(a, along);
            expect(p.$1, closeTo(a, 1e-9));
            expect(p.$2, closeTo(along, 1e-9));
            expect(p.$3, closeTo(0, 1e-9));
          }
        }
      }
    }
  });

  test('the paper never stretches: within a slice nothing moves apart, and '
      'across slice lines nothing moves further apart than it was', () {
    final random = math.Random(7);
    for (final angle in angles) {
      for (final t in progresses) {
        for (final (fingerAcross, fingerStart) in [(0.0, 0.0), (0.43, 0.4)]) {
          final f = slices(angle, t, fingerStart, fingerAcross: fingerAcross);
          for (var k = 0; k < 400; k++) {
            final a = random.nextDouble() * width;
            final s = random.nextDouble();
            final a2 = (a + (random.nextDouble() - 0.5) * 0.04).clamp(
              0.0,
              width,
            );
            final s2 = (s + (random.nextDouble() - 0.5) * 0.04).clamp(0.0, 1.0);
            final flat = math.sqrt((a - a2) * (a - a2) + (s - s2) * (s - s2));
            final moved = distance(f.position(a, s), f.position(a2, s2));
            int slice(double a, double s) =>
                math.min(f.n - 1, (f.placeOf(a, s) * f.n).floor());
            if (slice(a, s) == slice(a2, s2)) {
              expect(moved, closeTo(flat, 1e-9));
            } else {
              expect(moved, lessThanOrEqualTo(flat + 1e-9));
            }
          }
        }
      }
    }
  });

  test('neighbouring slices meet along the line they share', () {
    for (final angle in angles) {
      for (final t in progresses) {
        final f = slices(angle, t, 0.0);
        for (var i = 1; i < strips; i++) {
          final line = f.line(i);
          for (final r in [0.2, 0.5, 0.9]) {
            final a = line.pointA + r * line.dirA;
            final s = line.pointS + r * line.dirS;
            if (a < 0 || a > width || s < 0 || s > 1) continue;
            // Just either side of the line: the paper is in one piece.
            const e = 1e-7;
            final before = f.position(a + e * line.dirS, s - e * line.dirA);
            final after = f.position(a - e * line.dirS, s + e * line.dirA);
            expect(distance(before, after), lessThan(1e-5));
          }
        }
      }
    }
  });

  test('with no angle the paper faces as the side view\'s does: at each '
      'strip end between the directions of the strips meeting there', () {
    for (final t in progresses) {
      final e = ends(t, 0.3);
      final f = slices(0, t, 0.3, fingerAcross: 0.5);
      for (var i = 0; i <= strips; i++) {
        final psi = i == 0
            ? e.directions[0]
            : i == strips
            ? e.directions[strips - 1]
            : (e.directions[i - 1] + e.directions[i]) / 2;
        for (final across in [0.0, 0.6, width]) {
          final normal = f.normalAt(across, i / strips);
          expect(normal.$1, closeTo(0, 1e-9));
          expect(normal.$2, closeTo(-math.sin(psi), 1e-9));
          expect(normal.$3, closeTo(math.cos(psi), 1e-9));
        }
      }
    }
  });

  test('the paper\'s normal is a unit vector that turns smoothly across the '
      'slice lines, at any angle', () {
    for (final angle in angles) {
      for (final t in progresses) {
        for (final fingerAcross in fingerAcrosses) {
          final f = slices(angle, t, 0.3, fingerAcross: fingerAcross);
          for (var i = 1; i < strips; i++) {
            final line = f.line(i);
            for (final r in [0.2, 0.5, 0.9]) {
              final a = line.pointA + r * line.dirA;
              final s = line.pointS + r * line.dirS;
              if (a < 0 || a > width || s < 0 || s > 1) continue;
              // Just either side of the line, the normals differ only by
              // how much they turn over that distance, without a jump. The
              // step stays clear of the lines either side, which can lie
              // closer (see the next test).
              const e = 1e-9;
              if (f.beyondPlace((i - 1) / f.n, a, s).abs() < 2 * e ||
                  f.beyondPlace((i + 1) / f.n, a, s).abs() < 2 * e) {
                continue;
              }
              final before = f.normalAt(a + e * line.dirS, s - e * line.dirA);
              final after = f.normalAt(a - e * line.dirS, s + e * line.dirA);
              expect(distance(before, (0, 0, 0)), closeTo(1, 1e-12));
              expect(distance(before, after), lessThan(1e-6));
            }
          }
        }
      }
    }
  });

  test('pulled at 90° from the hinge\'s start, the lines up to the held spot '
      'lie along the page\'s edge, and the rest of the page is the first '
      'slice, turned about the hinge only', () {
    for (final t in progresses) {
      final psi = ends(t, 0.3).directions[0];
      final f = slices(90, t, 0.3);
      for (var i = 1; i <= (0.7 * strips).round(); i++) {
        final line = f.line(i);
        final r = (1 - line.pointS) / line.dirS;
        expect(line.pointA + r * line.dirA, closeTo(0, 1e-12));
      }
      for (var a = 0.01; a <= width - 0.01 + 1e-9; a += (width - 0.02) / 6) {
        for (var along = 0.0; along <= 1 + 1e-9; along += 0.1) {
          final p = f.position(a, along);
          expect(p.$1, closeTo(a, 1e-9));
          expect(p.$2, closeTo(along * math.cos(psi), 1e-9));
          expect(p.$3, closeTo(along * math.sin(psi), 1e-9));
        }
      }
    }
  });

  test('a small change of angle moves the paper a little, from 0 too', () {
    for (final t in [0.3, 0.6]) {
      LeanSlices? before;
      for (var k = 0; k <= 1800; k++) {
        final f = slices(k / 20, t, 0.3, fingerAcross: 0.35);
        if (before != null) {
          for (final (a, along) in [(0.0, 1.0), (0.7, 1.0), (width, 1.0)]) {
            expect(
              distance(f.position(a, along), before.position(a, along)),
              lessThan(0.02),
              reason: 'angle ${k / 20}, t $t',
            );
          }
        }
        before = f;
      }
    }
  });

  test('within 1e-4 of 0, at the smallest angles too, the page does not '
      'lean: it lies as the straight page', () {
    for (final angle in [1e-4 / 2, 1e-15, 1e-300, double.minPositive]) {
      for (final t in [0.3, 0.6, 0.9]) {
        final leaned = slices(angle, t, 0.3, fingerAcross: 0.35);
        final straight = slices(0, t, 0.3, fingerAcross: 0.35);
        expect(leaned.leans, isFalse, reason: 'angle $angle');
        for (final a in [0.0, 0.7, width]) {
          for (final along in [0.0, 0.5, 1.0]) {
            expect(
              leaned.position(a, along),
              straight.position(a, along),
              reason: 'angle $angle, t $t, ($a, $along)',
            );
          }
        }
      }
    }
    expect(slices(1e-4, 0.6, 0.3).leans, isTrue);
  });

  test('the slice lines up to the held spot pass through one point on the '
      'hinge\'s line and cross the line through the held spot square to the '
      'hinge at their places; the held spot\'s line is square to the pull', () {
    for (final angle in [17.0, 34.0, 45.0, 69.0]) {
      for (final (fingerAcross, fingerStart) in [(0.0, 0.0), (0.07, 0.5)]) {
        final held = fingerAcross * width;
        final f = slices(angle, 0.4, fingerStart, fingerAcross: fingerAcross);
        final heldAlong = 1 - fingerStart;
        final k = (heldAlong * strips).round();
        final first = f.line(0);
        expect(first.pointS, 0);
        for (var i = 0; i <= k; i++) {
          final line = f.line(i);
          expect(line.pointA, closeTo(first.pointA, 1e-12));
          expect(line.pointS, 0);
          // Where it crosses the line across = held.
          final r = (held - line.pointA) / line.dirA;
          expect(line.pointS + r * line.dirS, closeTo(i / strips, 1e-9));
        }
        final l = f.line(k);
        final radians = angle * math.pi / 180;
        expect(
          l.dirA * math.sin(radians) - l.dirS * math.cos(radians),
          closeTo(0, 1e-12),
        );
      }
    }
  });

  test('pulled further round than the paper can follow, the slices fan from '
      'the hinge\'s start to the held spot', () {
    // Held at the free edge's corner at the hinge's far end, and pulled
    // nearly along the hinge toward that end.
    final f = slices(86, 0.4, 0.0, fingerAcross: 1);
    final first = f.line(0);
    expect(first.pointA, 0);
    final last = f.line(strips);
    final r = width / last.dirA;
    expect(last.pointS + r * last.dirS, closeTo(1, 1e-9));
  });

  test('pulled at 90° and held at the hinge\'s start, only the first slice '
      'has width; otherwise every slice has', () {
    final directions = Float64List.fromList([
      for (var i = 0; i < 20; i++) 0.1 * i,
    ]);
    LeanSlices slicesOf(double leanAngle, double fingerAcross) => LeanSlices(
      leanAngle: leanAngle,
      fingerAcross: fingerAcross,
      fingerStart: 0.3,
      directions: directions,
      width: 0.8,
    );
    final along = slicesOf(90, 0);
    expect(along.hasWidth(0), isTrue);
    for (var i = 1; i < along.n; i++) {
      expect(along.hasWidth(i), isFalse, reason: 'slice $i');
    }
    for (final (leanAngle, fingerAcross) in const [
      (89.999, 0.0),
      (90.0, 0.01),
      (45.0, 0.0),
      (0.0, 0.5),
    ]) {
      final slices = slicesOf(leanAngle, fingerAcross);
      for (var i = 0; i < slices.n; i++) {
        expect(slices.hasWidth(i), isTrue, reason: '$leanAngle, slice $i');
      }
    }
  });

  group('paper the turns would carry into the book', () {
    // Pulled at 60°, held 0.65 of the way along the hinge and 0.3 in from the
    // free edge, a fifth of the way through the turn: the slices toward the
    // free edge pass well below the stack's top within the page.
    final into = slices(60, 0.2, 0.3, fingerAcross: 0.65);

    // The flat points of slice [i] on a grid over the page, and where the
    // side view's turns lay them.
    List<((double, double), (double, double, double))> pointsOf(
      LeanSlices of,
      int i,
    ) => [
      for (var a = 0.0; a <= of.width; a += 0.02)
        for (var s = 0.0; s <= 1; s += 0.02)
          if (math.min(of.n - 1, (of.placeOf(a, s) * of.n).floor()) == i)
            ((a, s), of.position(a, s)),
    ];

    bool inBook(LeanSlices of, (double, double, double) point) =>
        point.$3 < 0 &&
        point.$1 >= 0 &&
        point.$1 <= of.width &&
        point.$2 >= 0 &&
        point.$2 <= 1;

    test('a slice turns up where its turn carries some of its paper into '
        'the book: below the stack\'s top within the original page', () {
      var turning = 0;
      for (var i = 0; i < into.n; i++) {
        if (pointsOf(into, i).any((p) => inBook(into, p.$2))) {
          expect(into.turnsUp(i), isTrue, reason: 'slice $i');
          turning++;
        }
      }
      expect(turning, greaterThan(10));
    });

    test('paper turned up lies on the stack\'s top and keeps its size and '
        'shape', () {
      var tested = 0;
      for (var i = 0; i < into.n; i++) {
        if (!into.turnsUp(i)) continue;
        final below = [
          for (final (_, at) in pointsOf(into, i))
            if (LeanSlices.belowTop(at.$2, at.$3)) at,
        ];
        for (var k = 0; k < below.length; k++) {
          final up = into.turnedUp(i, below[k]);
          expect(up.$3, 0, reason: 'slice $i');
          for (var m = k + 1; m < below.length; m += 7) {
            expect(
              distance(up, into.turnedUp(i, below[m])),
              closeTo(distance(below[k], below[m]), 1e-12),
              reason: 'slice $i',
            );
            tested++;
          }
        }
      }
      expect(tested, greaterThan(100));
    });

    test('paper turned up continues out from where its slice meets the top, '
        'which stays put, not folded back under the paper above', () {
      var tested = 0;
      for (var i = 0; i < into.n; i++) {
        if (!into.turnsUp(i)) continue;
        final points = pointsOf(into, i);
        for (final ((a0, s0), below) in points) {
          if (!LeanSlices.belowTop(below.$2, below.$3)) continue;
          for (final ((a1, s1), above) in points) {
            if (above.$3 <= 0) continue;
            // Where the flat line between the two meets the top.
            final f = below.$3 / (below.$3 - above.$3);
            final meet = into.position(a0 + f * (a1 - a0), s0 + f * (s1 - s0));
            expect(
              distance(into.turnedUp(i, meet), meet),
              lessThan(1e-12),
              reason: 'slice $i',
            );
            final up = into.turnedUp(i, below);
            final outward =
                (up.$1 - meet.$1) * (above.$1 - meet.$1) +
                (up.$2 - meet.$2) * (above.$2 - meet.$2);
            expect(outward, lessThan(0), reason: 'slice $i');
            tested++;
            break;
          }
        }
      }
      expect(tested, greaterThan(100));
    });

    test('a slice that faces down turns its paper below the top up onto it '
        'as one facing up does: out from where its plane meets the top, as '
        'far from there as it was', () {
      // Held at the free edge's corner at the hinge's far end of a page as
      // wide as it is long, pulled at 45°, nearly halfway through the turn,
      // slices that face down turn up. Their paper below the top is a
      // rounding's worth at the hinge's start, so points of their planes are
      // taken, along each one's first line and square to it on the paper.
      final f = LeanSlices(
        leanAngle: 45,
        fingerAcross: 1,
        fingerStart: 0,
        directions: ends(0.46, 0).directions,
        width: 1,
      );
      var tested = 0;
      for (var i = 0; i < f.n; i++) {
        final (nx, ny, nz) = f.sliceNormal(i);
        if (!f.turnsUp(i) || nz >= 0) continue;
        final (:pointA, :pointS, :dirA, :dirS) = f.line(i);
        final (ox, oy, oz) = f.position(pointA, pointS);
        final (px, py, pz) = f.position(pointA + dirA, pointS + dirS);
        final (dx, dy, dz) = (px - ox, py - oy, pz - oz);
        final (ex, ey, ez) = (
          ny * dz - nz * dy,
          nz * dx - nx * dz,
          nx * dy - ny * dx,
        );
        (double, double, double) inPlane(double u, double v) =>
            (ox + u * dx + v * ex, oy + u * dy + v * ey, oz + u * dz + v * ez);
        final points = [
          for (var u = -2.0; u <= 2; u += 0.25)
            for (var v = -2.0; v <= 2; v += 0.25) inPlane(u, v),
        ];
        for (final below in points) {
          if (!LeanSlices.belowTop(below.$2, below.$3)) continue;
          for (final above in points.where((p) => p.$3 > 0)) {
            final share = below.$3 / (below.$3 - above.$3);
            final meet = (
              below.$1 + share * (above.$1 - below.$1),
              below.$2 + share * (above.$2 - below.$2),
              0.0,
            );
            final up = f.turnedUp(i, below);
            final outward =
                (up.$1 - meet.$1) * (above.$1 - meet.$1) +
                (up.$2 - meet.$2) * (above.$2 - meet.$2);
            expect(up.$3, 0, reason: 'slice $i');
            expect(outward, lessThan(0), reason: 'slice $i');
            expect(
              distance(up, meet),
              closeTo(distance(below, meet), 1e-12),
              reason: 'slice $i',
            );
            tested++;
          }
        }
      }
      expect(tested, greaterThan(1000));
    });

    test('a point of a slice line turned up lies halfway between where the '
        'slices either side lay it, facing as they do', () {
      var tested = 0;
      for (var i = 1; i < into.n; i++) {
        if (!into.turnsUp(i - 1) || !into.turnsUp(i)) continue;
        final (:pointA, :pointS, :dirA, :dirS) = into.line(i);
        for (var r = -2.0; r <= 2; r += 0.01) {
          final (a, s) = (pointA + r * dirA, pointS + r * dirS);
          if (a < 0 || a > width || s < 0 || s > 1) continue;
          final at = into.position(a, s);
          final turned = into.turnedUpOnLine(i, at);
          if (!LeanSlices.belowTop(at.$2, at.$3)) {
            expect(turned, isNull);
            continue;
          }
          final (x0, y0, _) = into.turnedUp(i - 1, at);
          final (x1, y1, _) = into.turnedUp(i, at);
          expect(turned!.$1, closeTo((x0 + x1) / 2, 1e-12));
          expect(turned.$2, closeTo((y0 + y1) / 2, 1e-12));
          expect(turned.$3, 0);
          expect(into.turnedUpLineNormal(i), into.turnedUpNormal(i));
          tested++;
        }
      }
      expect(tested, greaterThan(20));
    });

    test('paper below the stack\'s top behind the hinge, and slices turned '
        'more than half a turn, are left as they lie', () {
      expect(LeanSlices.belowTop(0.1, -0.1), isTrue);
      expect(LeanSlices.belowTop(-0.1, -0.1), isFalse);
      expect(LeanSlices.belowTop(0, -0.1), isFalse);
      expect(LeanSlices.belowTop(0.1, 0), isFalse);
      // Nearly all the way round a full turn: the slices past half a turn
      // lie under the stack, below its top in front of the hinge.
      final round = LeanSlices(
        leanAngle: 30,
        fingerAcross: 0.5,
        fingerStart: 0,
        directions: PageTurnPainter.stripEnds(
          t: 0.9,
          curlIntensity: 1,
          completionAngle: 360,
          fingerStart: 0,
          strips: strips,
        ).directions,
        width: width,
      );
      var under = 0;
      for (var i = 0; i < round.n; i++) {
        if (!pointsOf(round, i).any((p) => inBook(round, p.$2))) continue;
        expect(round.turnsUp(i), isFalse, reason: 'slice $i');
        under++;
      }
      expect(under, greaterThan(0));
    });

    test('a slice whose paper goes below the stack\'s top only beside the '
        'book is left as it lies', () {
      // A narrow page in five strips, its fifth slice reaching past the
      // page's side below the top a fifth of the way through the turn.
      final beside = LeanSlices(
        leanAngle: 18,
        fingerAcross: 0.2,
        fingerStart: 0.6,
        directions: PageTurnPainter.stripEnds(
          t: 0.2,
          curlIntensity: 1,
          completionAngle: 180,
          fingerStart: 0.6,
          strips: 5,
        ).directions,
        width: 0.03,
      );
      final points = [
        for (var a = 0.0; a <= beside.width; a += 0.001)
          for (var s = 0.0; s <= 1; s += 0.005)
            if (math.min(4, (beside.placeOf(a, s) * 5).floor()) == 4)
              beside.position(a, s),
      ];
      expect(points.any((p) => LeanSlices.belowTop(p.$2, p.$3)), isTrue);
      expect(points.any((p) => inBook(beside, p)), isFalse);
      expect(beside.turnsUp(4), isFalse);
    });
  });
}
