import 'package:flutter_test/flutter_test.dart';
import 'package:page_turn_animation/src/page_turn_painter.dart';

void main() {
  group('PageTurnPolygon', () {
    test('cuts a polygon across a plane into its part inside and its part '
        'outside, meeting where its edges cross the plane, each corner '
        'there carrying its flat point and darkness', () {
      // A unit square on paper, as dark as it is far across, cut where it
      // is half way across.
      final square = _onPaper([
        (0.0, 0.0, 0.0),
        (1.0, 0.0, 0.0),
        (1.0, 1.0, 0.0),
        (0.0, 1.0, 0.0),
      ]);
      final inside = PageTurnPolygon(PageTurnPolygon.onPaper);
      final outside = PageTurnPolygon(PageTurnPolygon.onPaper);
      square.cut((1, 0, 0, -0.5), inside, outside);
      expect(_cornersOf(inside), [
        (0.5, 0.0, 0.0, 0.5, 0.0, 0.5),
        (1.0, 0.0, 0.0, 1.0, 0.0, 1.0),
        (1.0, 1.0, 0.0, 1.0, 1.0, 1.0),
        (0.5, 1.0, 0.0, 0.5, 1.0, 0.5),
      ]);
      expect(_cornersOf(outside), [
        (0.0, 0.0, 0.0, 0.0, 0.0, 0.0),
        (0.5, 0.0, 0.0, 0.5, 0.0, 0.5),
        (0.5, 1.0, 0.0, 0.5, 1.0, 0.5),
        (0.0, 1.0, 0.0, 0.0, 1.0, 0.0),
      ]);
    });

    test('puts a corner on the plane in both parts', () {
      final triangle = _inSpace([
        (0.0, 1.0, 0.0),
        (1.0, -1.0, 0.0),
        (-1.0, -1.0, 0.0),
      ]);
      final inside = PageTurnPolygon(PageTurnPolygon.inSpace);
      final outside = PageTurnPolygon(PageTurnPolygon.inSpace);
      triangle.cut((1, 0, 0, 0), inside, outside);
      expect(_pointsOf(inside), [
        (0.0, 1.0, 0.0),
        (1.0, -1.0, 0.0),
        (0.0, -1.0, 0.0),
      ]);
      expect(_pointsOf(outside), [
        (0.0, 1.0, 0.0),
        (0.0, -1.0, 0.0),
        (-1.0, -1.0, 0.0),
      ]);
    });

    test(
      'puts a polygon on one side of the plane, but for corners on it, '
      'wholly in that side\'s part, and one lying in the plane inside it',
      () {
        final corners = [(0.0, 0.0, 0.0), (1.0, 0.0, 0.0), (0.0, 1.0, 0.0)];
        final triangle = _inSpace(corners);
        final inside = PageTurnPolygon(PageTurnPolygon.inSpace);
        final outside = PageTurnPolygon(PageTurnPolygon.inSpace);
        for (final (plane, inPart, outPart) in [
          ((1.0, 0.0, 0.0, 0.0), corners, <(double, double, double)>[]),
          ((-1.0, 0.0, 0.0, 0.0), <(double, double, double)>[], corners),
          ((0.0, 0.0, 1.0, 0.0), corners, <(double, double, double)>[]),
        ]) {
          triangle.cut(plane, inside, outside);
          expect(_pointsOf(inside), inPart, reason: 'inside $plane');
          expect(_pointsOf(outside), outPart, reason: 'outside $plane');
        }
        // Without a polygon for the part outside, it is left out.
        triangle.cut((-1, 0, 0, 0), inside);
        expect(inside.length, 0);
      },
    );

    test('puts the same corner on an edge, to the last bit, whichever way '
        'round a polygon runs along it', () {
      const p = (0.1, 0.7, 0.3), q = (0.9, 0.2, 0.05);
      const plane = (1.0, 0.3, 0.7, -0.6);
      // Worked out from either end, this edge's crossing differs in its last
      // bits.
      (double, double, double) from(
        (double, double, double) end,
        (double, double, double) other,
      ) {
        final f = _over(plane, end) / (_over(plane, end) - _over(plane, other));
        return (
          end.$1 + f * (other.$1 - end.$1),
          end.$2 + f * (other.$2 - end.$2),
          end.$3 + f * (other.$3 - end.$3),
        );
      }

      expect(from(p, q), isNot(from(q, p)));
      final one = _inSpace([p, q, (0.9, 0.9, 0.0)]);
      final other = _inSpace([q, p, (0.0, 0.0, 0.0)]);
      final inside = PageTurnPolygon(PageTurnPolygon.inSpace);
      final otherInside = PageTurnPolygon(PageTurnPolygon.inSpace);
      one.cut(plane, inside);
      other.cut(plane, otherInside);
      expect(_pointsOf(otherInside), contains(_pointsOf(inside).first));
    });

    test('starts each part without the corners it had before', () {
      final triangle = _inSpace([
        (0.0, 0.0, 0.0),
        (1.0, 0.0, 0.0),
        (0.0, 1.0, 0.0),
      ]);
      final inside = _inSpace([(5.0, 5.0, 5.0)]);
      final outside = _inSpace([(6.0, 6.0, 6.0)]);
      triangle.cut((1, 0, 0, 0), inside, outside);
      expect(inside.length, 3);
      expect(outside.length, 0);
    });

    test('adds a polygon\'s middle as the mean of its corners', () {
      final square = _onPaper([
        (0.0, 0.0, 0.0),
        (1.0, 0.0, 0.0),
        (1.0, 1.0, 0.0),
        (0.0, 1.0, 0.0),
      ]);
      final middle = PageTurnPolygon(PageTurnPolygon.onPaper)
        ..addMiddle(square);
      expect(_cornersOf(middle), [(0.5, 0.5, 0.0, 0.5, 0.5, 0.5)]);
    });
  });
}

/// How far [point] is inside [plane].
double _over(
  (double, double, double, double) plane,
  (double, double, double) point,
) => plane.$1 * point.$1 + plane.$2 * point.$2 + plane.$3 * point.$3 + plane.$4;

/// A polygon in space with [corners].
PageTurnPolygon _inSpace(List<(double, double, double)> corners) {
  final polygon = PageTurnPolygon(PageTurnPolygon.inSpace);
  for (final (x, y, z) in corners) {
    polygon.add(x, y, z);
  }
  return polygon;
}

/// A polygon on paper with [corners], each its own flat point (a = x,
/// s = y) and as dark as it is far across (d = x).
PageTurnPolygon _onPaper(List<(double, double, double)> corners) {
  final polygon = PageTurnPolygon(PageTurnPolygon.onPaper);
  for (final (x, y, z) in corners) {
    polygon.addOnPaper(x, y, z, x, y, x);
  }
  return polygon;
}

List<(double, double, double)> _pointsOf(PageTurnPolygon polygon) => [
  for (var k = 0; k < polygon.length; k++)
    (polygon.x(k), polygon.y(k), polygon.z(k)),
];

List<(double, double, double, double, double, double)> _cornersOf(
  PageTurnPolygon polygon,
) => [
  for (var k = 0; k < polygon.length; k++)
    (
      polygon.x(k),
      polygon.y(k),
      polygon.z(k),
      polygon.a(k),
      polygon.s(k),
      polygon.d(k),
    ),
];
