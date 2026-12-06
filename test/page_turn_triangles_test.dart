import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:page_turn_animation/src/page_turn_painter.dart';

void main() {
  group('PageTurnTriangles', () {
    test('shares each point\'s vertex among the triangles through it until '
        'they are drawn, and then gives it a vertex again', () {
      final triangles = _through(const [(0, 0), (10, 0), (10, 10), (0, 10)]);
      final spots = Float32List.fromList([0, 0, 1, 0, 1, 1, 0, 1]);
      final colours = Int32List.fromList([
        0x10000001,
        0x10000002,
        0x10000003,
        0x10000004,
      ]);
      triangles
        ..addPoints(0, 1, 2, colours, spots)
        ..addPoints(0, 2, 3, colours, spots);
      expect(triangles.vertexCount, 4);
      expect(triangles.cornersDrawn, [
        (0.0, 0.0, 0x10000001, 0.0, 0.0),
        (10.0, 0.0, 0x10000002, 1.0, 0.0),
        (10.0, 10.0, 0x10000003, 1.0, 1.0),
        (0.0, 0.0, 0x10000001, 0.0, 0.0),
        (10.0, 10.0, 0x10000003, 1.0, 1.0),
        (0.0, 10.0, 0x10000004, 0.0, 1.0),
      ]);

      // Drawn: the next triangles, in other colours, give the points
      // vertices of their own.
      triangles.clear();
      expect(triangles.isEmpty, isTrue);
      final later = Int32List.fromList([
        0x20000001,
        0x20000002,
        0x20000003,
        0x20000004,
      ]);
      triangles.addPoints(0, 2, 3, later, spots);
      expect(triangles.vertexCount, 3);
      expect(triangles.cornersDrawn, [
        (0.0, 0.0, 0x20000001, 0.0, 0.0),
        (10.0, 10.0, 0x20000003, 1.0, 1.0),
        (0.0, 10.0, 0x20000004, 0.0, 1.0),
      ]);
    });

    test('gives each corner of a polygon\'s triangles a vertex of its own', () {
      final triangles = _through(const []);
      for (final (x, y) in const [(0, 0), (10, 0), (0, 10), (0, 0), (0, 10)]) {
        triangles.add(x.toDouble(), y.toDouble(), 0x10000001, x / 10, y / 10);
      }
      triangles.add(-10, 0, 0x10000001, -1, 0);
      expect(triangles.vertexCount, 6);
      expect(triangles.cornersDrawn, [
        (0.0, 0.0, 0x10000001, 0.0, 0.0),
        (10.0, 0.0, 0x10000001, 1.0, 0.0),
        (0.0, 10.0, 0x10000001, 0.0, 1.0),
        (0.0, 0.0, 0x10000001, 0.0, 0.0),
        (0.0, 10.0, 0x10000001, 0.0, 1.0),
        (-10.0, 0.0, 0x10000001, -1.0, 0.0),
      ]);
    });

    test('draws a triangle thinner than the least blended thickness all in '
        'the mean of its corners\' colours, with vertices of its own', () {
      // Points 0, 1 and 2 lie a thousandth of a pixel off a line; their
      // colours' mean is 0x40, 0x00, 0x55, 0x55.
      final triangles = _through(const [
        (0, 0),
        (100, 0),
        (50, 0.001),
        (50, 50),
      ]);
      final colours = Int32List.fromList([
        0x40000000,
        0x400000FF,
        0x4000FF00,
        0x40FF0000,
      ]);
      final spots = Float32List(8);
      triangles
        ..addPoints(0, 1, 2, colours, spots)
        ..addPoints(0, 1, 3, colours, spots);
      expect(
        [for (final (_, _, colour, _, _) in triangles.cornersDrawn) colour],
        [
          0x40005555,
          0x40005555,
          0x40005555,
          0x40000000,
          0x400000FF,
          0x40FF0000,
        ],
      );
      expect(triangles.vertexCount, 6);

      // The same corners as a polygon's.
      triangles.clear();
      for (final (x, y, colour) in const [
        (0.0, 0.0, 0x40000000),
        (100.0, 0.0, 0x400000FF),
        (50.0, 0.001, 0x4000FF00),
      ]) {
        triangles.add(x, y, colour, 0, 0);
      }
      expect(
        [for (final (_, _, colour, _, _) in triangles.cornersDrawn) colour],
        [0x40005555, 0x40005555, 0x40005555],
      );
    });

    test('holds as many vertices as 16-bit indices reach, and no more', () {
      const most = 1 << 16;
      final triangles = _through(const []);
      for (var k = 0; k < most - 3; k++) {
        triangles.add(k.toDouble(), 0, 0, 0, 0);
      }
      expect(triangles.hasRoom(3), isTrue);
      expect(triangles.hasRoom(4), isFalse);
      for (var k = most - 3; k < most; k++) {
        triangles.add(k.toDouble(), 0, 0, 0, 0);
      }
      expect(triangles.hasRoom(1), isFalse);
      // Each corner is drawn where it was added: no index ran past 16 bits.
      expect(
        [for (final (x, _, _, _, _) in triangles.cornersDrawn) x],
        [for (var k = 0; k < most; k++) k.toDouble()],
      );

      triangles.clear();
      expect(triangles.hasRoom(most), isTrue);
    });
  });
}

/// The triangles through points seen on the canvas at [points].
PageTurnTriangles _through(List<(num, num)> points) => PageTurnTriangles(
  Float64List.fromList([for (final (x, _) in points) x.toDouble()]),
  Float64List.fromList([for (final (_, y) in points) y.toDouble()]),
  points.length,
);
