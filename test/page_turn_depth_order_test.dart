import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:page_turn_animation/src/page_turn_depth_order.dart';

void main() {
  group('PageTurnDepthOrder', () {
    test('paints the nearer of two overlapping pieces after the other', () {
      // The first square given is nearer the camera.
      final pieces = _Pieces([
        (corners: _square(5, 5, 10), nearness: (0.0, 0.0, 2.0)),
        (corners: _square(0, 0, 10), nearness: (0.0, 0.0, 1.0)),
      ]);
      final order = pieces.order();
      expect([for (final p in order) p.piece], [1, 0]);
      expect(order.every((p) => p.cuts.isEmpty), isTrue);
    });

    test('paints a piece wholly further by the measure first, even where its '
        'plane is the nearer', () {
      // The measures do not overlap, so they alone order the pieces: the
      // second is further by its measure, though nearer by its plane.
      final pieces = _Pieces(
        [
          (corners: _square(0, 0, 10), nearness: (0.0, 0.0, 1.0)),
          (corners: _square(5, 5, 10), nearness: (0.0, 0.0, 2.0)),
        ],
        ranges: [(0.0, 1.0), (2.0, 3.0)],
      );
      expect([for (final p in pieces.order()) p.piece], [1, 0]);
    });

    test('paints a piece wholly further by the measure before a nearer one '
        'it overlaps, though it is still waiting on pieces further down the '
        'order and its plane is the nearer', () {
      // In a row, each overlapping the next: G behind F, F behind E, and E
      // wholly further by the measure than D, though nearer by its plane
      // where they overlap. E waits on F, which waits on G, so E is still
      // waiting when D's turn comes.
      final pieces = _Pieces(
        [
          (corners: _rectangle(0, 0, 10, 10), nearness: (0.0, 0.0, 1.0)),
          (corners: _rectangle(8, 0, 18, 10), nearness: (0.0, 0.0, 2.0)),
          (corners: _rectangle(16, 0, 26, 10), nearness: (0.0, 0.0, 3.0)),
          (corners: _rectangle(24, 0, 34, 10), nearness: (0.0, 0.0, 2.5)),
        ],
        ranges: [(0.0, 2.0), (1.0, 5.5), (5.0, 6.0), (3.0, 4.0)],
      );
      expect([for (final p in pieces.order()) p.piece], [0, 1, 2, 3]);
    });

    test('orders two pieces that overlap by a sliver more than the '
        'tolerance, and not two that overlap by less', () {
      // The second is further by its plane, but by the measure it reaches
      // less far, so it would be painted second were they not ordered. They
      // overlap by 0.01 and by 1e-9.
      for (final (left, order) in const [
        (9.999, [1, 0]),
        (10 - 1e-10, [0, 1]),
      ]) {
        final pieces = _Pieces(
          [
            (corners: _rectangle(0, 0, 10, 10), nearness: (0.0, 0.0, 2.0)),
            (corners: _rectangle(left, 0, 20, 10), nearness: (0.0, 0.0, 1.0)),
          ],
          ranges: [(0.0, 2.0), (0.0, 1.0)],
        );
        expect(
          [for (final p in pieces.order()) p.piece],
          order,
          reason: 'second from $left',
        );
      }
    });

    test('cuts one of three pieces each over the next in a loop, so the '
        'nearest piece shows everywhere', () {
      // A along the bottom, B up the right and C along the diagonal: A is
      // over B at the bottom right, B over C at the top right and C over A
      // at the bottom left.
      final pieces = _Pieces([
        (corners: _rectangle(0, 0, 100, 10), nearness: (0.01, 0.0, 1.0)),
        (corners: _rectangle(90, 0, 100, 100), nearness: (0.0, 0.01, 1.5)),
        (
          corners: const [
            (-5.0, 5.0),
            (5.0, -5.0),
            (105.0, 95.0),
            (95.0, 105.0),
          ],
          nearness: (0.0, 0.0, 2.0),
        ),
      ]);
      final order = pieces.order();
      expect(order.any((p) => p.cuts.isNotEmpty), isTrue);
      pieces.expectNearestShows(order);
    });

    test('cuts the pieces of a loop of four, so the nearest piece shows '
        'everywhere', () {
      // Four bars round a square, each over the next at a corner.
      final pieces = _Pieces([
        (corners: _rectangle(0, 0, 100, 10), nearness: (0.01, 0.0, 1.0)),
        (corners: _rectangle(90, 0, 100, 100), nearness: (0.0, 0.01, 1.5)),
        (corners: _rectangle(0, 90, 100, 100), nearness: (-0.01, 0.0, 3.0)),
        (corners: _rectangle(0, 0, 10, 100), nearness: (0.0, 0.0, 2.0)),
      ]);
      final order = pieces.order();
      expect(order.any((p) => p.cuts.isNotEmpty), isTrue);
      pieces.expectNearestShows(order);
    });
  });

  group('keptByCut', () {
    // The cut keeps x ≥ 0.
    const cut = (1.0, 0.0, 0.0);

    test('keeps a corner on the cut once, and puts a corner only where an '
        'edge crosses it', () {
      // A triangle with a corner on the cut, an edge from it to a corner
      // outside, and an edge from there back in across the cut at (0, 2.5).
      expect(_kept(cut, const [(0, 0), (-10, -5), (10, 10)]), [
        (0.0, 0.0),
        (0.0, 2.5),
        (10.0, 10.0),
      ]);
    });

    test('keeps the corners of an edge along the cut once each', () {
      // A square with one edge on the cut and the rest outside it.
      expect(_kept(cut, const [(0, 0), (0, 10), (-10, 10), (-10, 0)]), [
        (0.0, 0.0),
        (0.0, 10.0),
      ]);
    });
  });
}

/// The corners [keptByCut] keeps of the polygon through [corners].
List<(double, double)> _kept(
  (double, double, double) cut,
  List<(num, num)> corners,
) {
  final x = Float64List.fromList([for (final (cx, _) in corners) cx * 1.0]);
  final y = Float64List.fromList([for (final (_, cy) in corners) cy * 1.0]);
  final keptX = Float64List(2 * corners.length);
  final keptY = Float64List(2 * corners.length);
  final count = keptByCut(
    cut,
    x,
    y,
    null,
    0,
    corners.length,
    keptX,
    keptY,
    null,
  );
  return [for (var k = 0; k < count; k++) (keptX[k], keptY[k])];
}

List<(double, double)> _square(double left, double top, double size) =>
    _rectangle(left, top, left + size, top + size);

List<(double, double)> _rectangle(
  double left,
  double top,
  double right,
  double bottom,
) => [(left, top), (right, top), (right, bottom), (left, bottom)];

/// Flat pieces on the canvas, each with its corners and its nearness to the
/// camera as a·x + b·y + c, (a, b, c); by default each piece's measure spans
/// one range, so that only how near they are where they overlap orders them,
/// and each is its own flat group.
class _Pieces {
  _Pieces(this.pieces, {List<(double, double)>? ranges})
    : ranges = ranges ?? [for (final _ in pieces) (0.0, 1.0)];

  final List<
    ({List<(double, double)> corners, (double, double, double) nearness})
  >
  pieces;
  final List<(double, double)> ranges;

  double nearnessAt(int piece, double x, double y) {
    final (a, b, c) = pieces[piece].nearness;
    return a * x + b * y + c;
  }

  List<PageTurnPaintedPiece> order() {
    final first = Int32List(pieces.length + 1);
    for (var p = 0; p < pieces.length; p++) {
      first[p + 1] = first[p] + pieces[p].corners.length;
    }
    final x = Float64List(first.last), y = Float64List(first.last);
    final w = Float64List(first.last);
    for (var p = 0; p < pieces.length; p++) {
      for (var k = 0; k < pieces[p].corners.length; k++) {
        final (cx, cy) = pieces[p].corners[k];
        x[first[p] + k] = cx;
        y[first[p] + k] = cy;
        w[first[p] + k] = nearnessAt(p, cx, cy);
      }
    }
    return PageTurnDepthOrder.order(
      x: x,
      y: y,
      w: w,
      first: first,
      near: Float64List.fromList([for (final (n, _) in ranges) n]),
      far: Float64List.fromList([for (final (_, f) in ranges) f]),
      group: Int32List.fromList([for (var p = 0; p < pieces.length; p++) p]),
    );
  }

  /// Every whole point is shown by the piece last painted over it, which is
  /// the nearest piece there.
  void expectNearestShows(List<PageTurnPaintedPiece> order) {
    for (var y = -10.5; y < 110; y++) {
      for (var x = -10.5; x < 110; x++) {
        int? nearest;
        for (var p = 0; p < pieces.length; p++) {
          if (!_inside(pieces[p].corners, x, y)) continue;
          if (nearest == null ||
              nearnessAt(p, x, y) > nearnessAt(nearest, x, y)) {
            nearest = p;
          }
        }
        int? shown;
        for (final (:piece, :cuts) in order) {
          if (_inside(pieces[piece].corners, x, y) &&
              cuts.every((cut) => cut.$1 * x + cut.$2 * y + cut.$3 >= 0)) {
            shown = piece;
          }
        }
        expect(shown, nearest, reason: '($x, $y)');
      }
    }
  }
}

/// Whether ([x], [y]) is inside the convex polygon through [corners].
bool _inside(List<(double, double)> corners, double x, double y) {
  var sign = 0;
  for (var k = 0; k < corners.length; k++) {
    final (x0, y0) = corners[k];
    final (x1, y1) = corners[(k + 1) % corners.length];
    final turn = (x1 - x0) * (y - y0) - (y1 - y0) * (x - x0);
    if (turn == 0) continue;
    final side = turn > 0 ? 1 : -1;
    if (sign == 0) sign = side;
    if (side != sign) return false;
  }
  return true;
}
