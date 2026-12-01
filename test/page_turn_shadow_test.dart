import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:page_turn_animation/page_turn_animation.dart';
import 'package:page_turn_animation/src/page_turn_lean.dart';
import 'package:page_turn_animation/src/page_turn_painter.dart';

import 'colors.dart';
import 'drawing_support.dart';

/// The side view's [strips] strip ends at turn progress [t].
({Float64List y, Float64List z, Float64List directions}) sideView(
  double t, {
  double completionAngle = PageTurnInputs.standardCompletionAngle,
  double fingerStart = PageTurnInputs.standardFingerStart,
  int strips = 100,
}) => PageTurnPainter.stripEnds(
  t: t,
  curlIntensity: 1,
  completionAngle: completionAngle,
  fingerStart: fingerStart,
  strips: strips,
);

/// Slice [j]'s corners on the flat page, in order round it.
List<(double, double)> sliceCorners(LeanSlices slices, int j) {
  var polygon = [
    (0.0, 0.0),
    (slices.width, 0.0),
    (slices.width, 1.0),
    (0.0, 1.0),
  ];
  final n = slices.n;
  polygon = cutFlat(polygon, (a, s) => slices.beyondPlace(j / n, a, s));
  if (j + 1 < n) {
    polygon = cutFlat(
      polygon,
      (a, s) => -slices.beyondPlace((j + 1) / n, a, s),
    );
  }
  return polygon;
}

/// The part of the flat [polygon] where [over] is at least 0.
List<(double, double)> cutFlat(
  List<(double, double)> polygon,
  double Function(double a, double s) over,
) {
  final kept = <(double, double)>[];
  for (var k = 0; k < polygon.length; k++) {
    final (a0, s0) = polygon[k];
    final (a1, s1) = polygon[(k + 1) % polygon.length];
    final v0 = over(a0, s0), v1 = over(a1, s1);
    if (v0 >= 0) kept.add((a0, s0));
    if ((v0 >= 0) != (v1 >= 0)) {
      final f = v0 / (v0 - v1);
      kept.add((a0 + f * (a1 - a0), s0 + f * (s1 - s0)));
    }
  }
  return kept;
}

/// The pixels of [painter] drawn on a page [page] hinged at the left, on a
/// white canvas twice its width with the page's place on the right: each
/// pixel's brightness, 0 to 255, row by row.
Future<List<double>> drawnOnWhite(PageTurnPainter painter, Size page) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawRect(
      Rect.fromLTWH(0, 0, 2 * page.width, page.height),
      Paint()..color = Colors.white,
    )
    ..translate(page.width, 0);
  painter.paint(canvas, page);
  final image = await recordedImage(
    recorder,
    2 * page.width.toInt(),
    page.height.toInt(),
  );
  final pixels = (await image.toByteData())!;
  image.dispose();
  return [
    for (var k = 0; k < pixels.lengthInBytes; k += 4)
      (pixels.getUint8(k) + pixels.getUint8(k + 1) + pixels.getUint8(k + 2)) /
          3,
  ];
}

/// The pixels of [painter] drawn on a page [page] hinged at the left, on a
/// white canvas holding the page's place, its length again beyond the hinge
/// and [margin] more on every side: each pixel's brightness, 0 to 255, row by
/// row, the canvas [width] pixels wide. Canvas pixel (x, y) is at
/// (x − page.width − margin, y − margin) from the hinge's start.
Future<({List<double> pixels, int width})> drawnInMargin(
  PageTurnPainter painter,
  Size page,
  double margin,
) async {
  final width = (2 * page.width + 2 * margin).toInt();
  final height = (page.height + 2 * margin).toInt();
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawRect(
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      Paint()..color = Colors.white,
    )
    ..translate(page.width + margin, margin);
  painter.paint(canvas, page);
  final image = await recordedImage(recorder, width, height);
  final bytes = (await image.toByteData())!;
  image.dispose();
  return (
    pixels: [
      for (var k = 0; k < bytes.lengthInBytes; k += 4)
        (bytes.getUint8(k) + bytes.getUint8(k + 1) + bytes.getUint8(k + 2)) / 3,
    ],
    width: width,
  );
}

/// Which of [pixels], [width] wide, the page covers or touches: drawn in
/// black on both sides with no shadows, those not white, and their
/// neighbours.
List<bool> footprint(List<double> pixels, int width) {
  final height = pixels.length ~/ width;
  final covered = List.filled(pixels.length, false);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      if (pixels[y * width + x] == 255) continue;
      for (var dy = -2; dy <= 2; dy++) {
        for (var dx = -2; dx <= 2; dx++) {
          final (u, v) = (x + dx, y + dy);
          if (u >= 0 && u < width && v >= 0 && v < height) {
            covered[v * width + u] = true;
          }
        }
      }
    }
  }
  return covered;
}

/// Where a lamp [height] page lengths over the hinge casts the paper of the
/// page folded by [slices] in the row [across] the page onto the stack's
/// level: the paper above the level, each slice's piece in the
/// row as the stretch of the level its shadow covers, how far along it from
/// the hinge (beyond the hinge, back from it), in page lengths.
List<(double, double)> castInRow(
  LeanSlices slices,
  double height,
  double across,
) {
  final cast = <(double, double)>[];
  for (var j = 0; j < slices.n; j++) {
    final points = [
      for (final (a, s) in sliceCorners(slices, j)) slices.position(a, s),
    ];
    final crossings = <(double, double)>[];
    for (var k = 0; k < points.length; k++) {
      final (x0, y0, z0) = points[k];
      final (x1, y1, z1) = points[(k + 1) % points.length];
      if (x0 == x1 || (across - x0) * (across - x1) > 0) continue;
      final f = (across - x0) / (x1 - x0);
      crossings.add((y0 + f * (y1 - y0), z0 + f * (z1 - z0)));
    }
    if (crossings.length < 2) continue;
    // The piece is the crossings furthest apart; its part above the level
    // on each side of the hinge casts its shadow on that side.
    var (p, q) = (crossings[0], crossings[1]);
    double apart((double, double) u, (double, double) w) =>
        (w.$1 - u.$1) * (w.$1 - u.$1) + (w.$2 - u.$2) * (w.$2 - u.$2);
    for (final u in crossings) {
      for (final w in crossings) {
        if (apart(u, w) > apart(p, q)) (p, q) = (u, w);
      }
    }
    for (final side in const [1.0, -1.0]) {
      var (from, to) = (0.0, 1.0);
      for (final (v0, v1) in [(p.$2, q.$2), (side * p.$1, side * q.$1)]) {
        if (v0 <= 0 && v1 <= 0) (from, to) = (1.0, 0.0);
        if (v0 <= 0 && v1 > 0) from = math.max(from, v0 / (v0 - v1));
        if (v0 > 0 && v1 <= 0) to = math.min(to, v0 / (v0 - v1));
      }
      if (!(to > from)) continue;
      double fall(double f) {
        final y = p.$1 + f * (q.$1 - p.$1), z = p.$2 + f * (q.$2 - p.$2);
        return height * y / (height - z);
      }

      final (a, b) = (fall(from), fall(to));
      cast.add((math.min(a, b), math.max(a, b)));
    }
  }
  return cast;
}

void main() {
  test('flat paper gets all the light', () {
    const lamp = PageTurnLamp(height: 2);
    for (var k = 0; k <= 100; k++) {
      expect(lamp.facing(k / 50 - 1, 0, 0, 1), 1, reason: '${k / 50 - 1}');
    }
  });

  test('paper sloping toward the lamp gets more light than paper sloping as '
      'far away from it', () {
    // Half a page length out from the hinge, tilted 30° either way: the light
    // it gets is its normal's share of the way to the lamp, against flat
    // paper's, (∓sin 30° · −0.5 + cos 30° · 2) / 2.
    const lamp = PageTurnLamp(height: 2);
    final (sin, cos) = (math.sin(math.pi / 6), math.cos(math.pi / 6));
    expect(lamp.facing(0.5, 0, -sin, cos), closeTo(0.991025, 1e-6));
    expect(lamp.facing(0.5, 0, sin, cos), closeTo(0.741025, 1e-6));
  });

  test('paper is shaded as dark as the light it does not get: the shadow '
      'colour at 60% of the shadow opacity times that share', () async {
    // A white page a fifth of the way through its turn, shaded black, its
    // back red so that the front is seen to be what is drawn. At each strip
    // end across the page's middle, its normal lies between its two strips'.
    // The light it gets is that normal's share of the way to the lamp,
    // lampDistanceFromPage over the hinge, against flat paper's at the same
    // place. The pixel there is white under black at 60% of the opacity
    // times the share it does not get, within two levels of 255.
    const page = Size(400, 300), progress = 0.2, strips = 100;
    const opacity = 0.9, height = 2.0;
    final white = await plainImage(Colors.white);
    final red = await plainImage(Colors.red);
    addTearDown(() {
      white.dispose();
      red.dispose();
    });
    final drawn = await Drawn.of(
      PageTurnPainter(
        image: white,
        backImage: red,
        progress: progress,
        direction: PageTurnDirection.forward,
        edge: PageTurnEdge.left,
        style: const PageTurnStyle(
          segments: strips,
          shadowOpacity: opacity,
          lampDistanceFromPage: height,
        ),
        completionAngle: 180,
      ),
      page,
    );
    final (:y, :z, :directions) = sideView(
      progress,
      completionAngle: 180,
      strips: strips,
    );
    final across = page.height / page.width / 2;
    var tested = 0;
    for (var i = 1; i < strips; i++) {
      final direction = (directions[i - 1] + directions[i]) / 2;
      final (ny, nz) = (-math.sin(direction), math.cos(direction));
      final rise = height - z[i];
      final lit = ((nz * rise - ny * y[i]) / rise).clamp(0.0, 1.0);
      final shade = opacity * 0.6 * (1 - lit);
      if (shade < 0.05) continue;
      final seen = seenOnCanvas((across, y[i], z[i]), page, PageTurnEdge.left);
      final colour = drawn.at(seen.dx, seen.dy)!;
      final reason = 'strip end $i';
      expect(colour.g, colour.r, reason: '$reason: the front is seen');
      expect(colour.r * 255, closeTo(255 * (1 - shade), 2), reason: reason);
      tested++;
    }
    expect(tested, greaterThan(10));
  });

  test('the arch the finger pushes up is drawn lighter where it rises from '
      'the hinge, toward the lamp, than where it falls away at as steep a '
      'slope', () async {
    // Just before the page lifts off, the arch rises steeply from the hinge
    // and falls to the free edge at one slope, 16.7°: across the page's
    // middle, the paper rising at the slope nearest that is lighter than all
    // of the paper falling at it.
    const page = Size(600, 300), progress = 0.16, strips = 100;
    final white = await plainImage(Colors.white);
    addTearDown(white.dispose);
    final drawn = await Drawn.of(
      PageTurnPainter(
        image: white,
        backImage: white,
        progress: progress,
        direction: PageTurnDirection.forward,
        edge: PageTurnEdge.left,
        style: const PageTurnStyle(segments: strips),
        completionAngle: 180,
        fingerStart: 0.5,
      ),
      page,
    );
    final (:y, :z, :directions) = sideView(
      progress,
      completionAngle: 180,
      fingerStart: 0.5,
    );
    // The brightness drawn at the middle of strip [i].
    double brightness(int i) {
      final along = seenAlong((y[i] + y[i + 1]) / 2, (z[i] + z[i + 1]) / 2);
      final colour = drawn.at(along * page.width, page.height / 2)!;
      return (colour.r + colour.g + colour.b) * 255 / 3;
    }

    final falling = directions[strips - 1];
    expect(falling * 180 / math.pi, closeTo(-16.7, 0.1));
    final rising = [for (var i = 0; i < strips && directions[i] > 0; i++) i]
        .reduce(
          (p, q) =>
              (directions[p] + falling).abs() < (directions[q] + falling).abs()
              ? p
              : q,
        );
    expect(directions[rising], closeTo(-falling, 0.02));
    for (var i = strips ~/ 2; i < strips; i++) {
      expect(directions[i], closeTo(falling, 1e-3), reason: 'strip $i');
      expect(brightness(rising), greaterThan(brightness(i)), reason: '$i');
    }
  });

  test(
    'curved paper is shaded smoothly, without steps from strip to strip',
    () async {
      // The page rolling over the hinge in a 360° turn, much of it curved, in
      // plain white so only its shading and shadow change across it. It is
      // drawn in memory onto a transparent canvas wide enough for the page's
      // place and the hinge's far side, and one row of pixels across it is
      // read; nothing is saved.
      const page = Size(800, 300);
      final plain = await plainImage(Colors.white);
      final recorder = ui.PictureRecorder();
      PageTurnPainter(
        image: plain,
        progress: 0.57,
        direction: PageTurnDirection.forward,
        edge: PageTurnEdge.left,
        style: const PageTurnStyle(segments: 100),
      ).paint(Canvas(recorder)..translate(page.width, 0), page);
      final drawn = await recordedImage(
        recorder,
        2 * page.width.toInt(),
        page.height.toInt(),
      );
      final pixels = (await drawn.toByteData())!;
      final row = page.height.toInt() ~/ 2, width = drawn.width;
      bool opaque(int x) => pixels.getUint8(4 * (row * width + x) + 3) == 255;
      double brightness(int x) {
        final at = 4 * (row * width + x);
        return (pixels.getUint8(at) +
                pixels.getUint8(at + 1) +
                pixels.getUint8(at + 2)) /
            3;
      }

      // A strip-to-strip step is a change from one pixel to the next that is
      // 2.5 or more (of 255) away from the slope over the three pixels on
      // either side; shading worked out once for each strip makes one at each
      // strip's edge. Where the page is drawn in full, there is none.
      final steps = <int>[];
      for (var x = 3; x + 4 < width; x++) {
        var drawnInFull = true;
        for (var j = x - 3; j <= x + 4; j++) {
          drawnInFull = drawnInFull && opaque(j);
        }
        if (!drawnInFull) continue;
        final slope =
            (brightness(x) -
                brightness(x - 3) +
                brightness(x + 4) -
                brightness(x + 1)) /
            6;
        final change = brightness(x + 1) - brightness(x);
        if ((change - slope).abs() >= 2.5) steps.add(x);
      }
      expect(steps, isEmpty);
      plain.dispose();
      drawn.dispose();
    },
  );

  test('the shadow and the shading leave out the shadow colour\'s alpha: a '
      'translucent colour draws as the opaque one', () async {
    final image = await plainImage(Colors.white);
    Future<List<double>> drawn(Color shadowColor) => drawnOnWhite(
      PageTurnPainter(
        image: image,
        progress: 0.3,
        direction: PageTurnDirection.forward,
        edge: PageTurnEdge.left,
        style: PageTurnStyle(shadowColor: shadowColor),
      ),
      const Size(300, 200),
    );

    expect(
      await drawn(Colors.blue.withValues(alpha: 0.25)),
      await drawn(Colors.blue),
    );
    image.dispose();
  });

  test('at an opacity of 0 nothing but the page is drawn', () async {
    final image = await plainImage(Colors.white);
    PageTurnPainter painter(double opacity) => PageTurnPainter(
      image: image,
      progress: 0.3,
      direction: PageTurnDirection.forward,
      edge: PageTurnEdge.left,
      style: PageTurnStyle(shadowOpacity: opacity, segments: 100),
    );

    // Only the page: its image laid over its triangles.
    final without = TestRecordingCanvas();
    painter(0).paint(without, const Size(300, 200));
    final drawn = [for (final call in without.invocations) call.invocation];
    expect(drawn, isNotEmpty);
    expect(drawn.map((call) => call.memberName).toSet(), {#drawVertices});
    expect(drawn.map((call) => call.positionalArguments[1]).toSet(), {
      BlendMode.srcOver,
    });

    // With shadows: first the shadow on the stack, one blurred shape clipped
    // to the stack's rectangle, then the same page in as many drawings, each
    // with its shading's colours over its image, or without an image (the
    // plain reverse) the shaded colours alone.
    final withShadows = TestRecordingCanvas();
    painter(0.9).paint(withShadows, const Size(300, 200));
    final calls = [for (final call in withShadows.invocations) call.invocation];
    expect(calls.take(4).map((call) => call.memberName), [
      #save,
      #clipRect,
      #drawPath,
      #restore,
    ]);
    final shadow = calls[2].positionalArguments[1] as Paint;
    expect(shadow.maskFilter, isNotNull);
    final page = calls.skip(4).toList();
    expect(page, hasLength(drawn.length));
    for (final call in page) {
      expect(call.memberName, #drawVertices);
      expect(
        call.positionalArguments[1],
        isIn([BlendMode.dstOver, BlendMode.dst]),
      );
    }
    image.dispose();
  });

  test('paper lying on a surface casts no shadow on it: before the turn and '
      'once the page has landed, nothing but the page is drawn', () async {
    final image = await plainImage(Colors.white);
    for (final angle in const [180.0, 200.0, 225.0, 250.0]) {
      for (final leanAngle in const [0.0, 30.0, -60.0]) {
        for (final (direction, progress) in const [
          (PageTurnDirection.forward, 0.0),
          (PageTurnDirection.forward, 1.0),
          (PageTurnDirection.backward, 0.0),
        ]) {
          final canvas = TestRecordingCanvas();
          PageTurnPainter(
            image: image,
            progress: progress,
            direction: direction,
            edge: PageTurnEdge.left,
            style: const PageTurnStyle(),
            completionAngle: angle,
            leanAngle: leanAngle,
            fingerAcross: 0,
          ).paint(canvas, const Size(300, 200));
          expect(
            canvas.invocations.map((call) => call.invocation.memberName),
            everyElement(#drawVertices),
            reason: '$angle° leaned $leanAngle°, $direction at $progress',
          );
        }
      }
    }
    image.dispose();
  });

  test('the shadow under the page falls only on the surfaces: the stack\'s '
      'top over the page\'s place, and the surface the page lands on where it '
      'is seen beside the stack, each from the paper on its own side of the '
      'hinge', () async {
    // A page 300 by 200 hinged at the left, on a canvas reaching past the
    // surfaces on every side: every pixel neither the page's nor within a
    // pixel of a surface it may fall on is left white.
    const page = Size(300, 200), margin = 40.0;
    const length = 300.0, width = 200 / 300;
    final white = await plainImage(Colors.white),
        black = await plainImage(Colors.black);
    for (final (angle, leanAngle, progress, beyond) in const [
      (180.0, 0.0, 0.02, false),
      (180.0, 0.0, 0.3, false),
      (180.0, 0.0, 0.5, true),
      (180.0, 45.0, 0.5, true),
      (180.0, -80.0, 0.45, true),
      (225.0, 0.0, 0.4, true),
      (225.0, 30.0, 0.4, true),
      (360.0, 0.0, 0.5, false),
      (360.0, 30.0, 0.6, false),
    ]) {
      // The page in [paper] on both sides, with shadows at [opacity].
      PageTurnPainter painter(ui.Image paper, double opacity) =>
          PageTurnPainter(
            image: paper,
            backImage: paper,
            progress: progress,
            direction: PageTurnDirection.forward,
            edge: PageTurnEdge.left,
            style: PageTurnStyle(shadowOpacity: opacity),
            completionAngle: angle,
            leanAngle: leanAngle,
            fingerAcross: 0,
          );
      final covered = footprint(
        (await drawnInMargin(painter(black, 0), page, margin)).pixels,
        (2 * length + 2 * margin).toInt(),
      );
      final (:pixels, width: canvasWidth) = await drawnInMargin(
        painter(white, 0.9),
        page,
        margin,
      );
      // The surfaces' outlines, each round the same way, the landing
      // surface's while the camera sees it beside the stack.
      final (cos, sin) = (
        math.cos(angle * math.pi / 180),
        math.sin(angle * math.pi / 180),
      );
      final surfaces = [
        for (final (ey, ez) in [(1.0, 0.0), if (angle < 263) (cos, sin)])
          [
            for (final (x, s) in [(0.0, 0.0), (width, 0.0), (width, 1.0)])
              seenOnCanvas((x, s * ey, s * ez), page, PageTurnEdge.left),
            seenOnCanvas((0, ey, ez), page, PageTurnEdge.left),
          ],
      ];
      // How far inside the convex [outline] the point (px, py) is, in
      // pixels, whichever way round it runs.
      double inside(List<Offset> outline, double px, double py) {
        var area = 0.0, least = double.infinity;
        for (var k = 0; k < outline.length; k++) {
          final a = outline[k], b = outline[(k + 1) % outline.length];
          area += a.dx * b.dy - b.dx * a.dy;
        }
        for (var k = 0; k < outline.length; k++) {
          final a = outline[k], b = outline[(k + 1) % outline.length];
          final edge = b - a;
          final side =
              (edge.dx * (py - a.dy) - edge.dy * (px - a.dx)) / edge.distance;
          least = math.min(least, area.sign * side);
        }
        return least;
      }

      final reason = '$angle° leaned $leanAngle° at $progress';
      var shadowBeyond = false;
      for (var k = 0; k < pixels.length; k++) {
        if (covered[k] || pixels[k] == 255) continue;
        final px = k % canvasWidth - length - margin + 0.5;
        final py = k ~/ canvasWidth - margin + 0.5;
        final within = surfaces.any((outline) => inside(outline, px, py) > -1);
        expect(within, isTrue, reason: '$reason: ($px, $py)');
        if (px < -1) shadowBeyond = true;
      }
      expect(shadowBeyond, beyond, reason: reason);
    }
    white.dispose();
    black.dispose();
  });

  test('the sharp shadow under the page is where the lamp casts the paper, '
      'row by row, in one darkness: the opacity\'s set share', () async {
    // In each row the lamp's light stays within the row, so each slice's
    // piece of paper there casts its shadow on a stretch of the level from
    // the lamp, exactly. The shadow drawn, sharp, is those
    // stretches: away from their ends, which the drawing places to within
    // a pixel, every pixel the page does not cover is either the shadow's
    // one darkness or white.
    const page = Size(534, 540);
    const length = 534.0, width = 540 / 534;
    final white = await plainImage(Colors.white),
        black = await plainImage(Colors.black);
    // The shadow is its colour at 60% of the opacity.
    const darkness = 0.9 * 0.6;
    for (final (lamp, leanAngle, fingerAcross, fingerStart, progress) in const [
      (2.0, 0.0, 0.5, 0.0, 0.0),
      (2.0, 0.0, 0.5, 0.0, 0.3),
      (1.3, 0.0, 0.5, 0.0, 0.3),
      (1.3, 0.0, 0.5, 0.0, 0.62),
      (2.0, 28.97, 0.3, 0.05, 0.31),
      (2.0, 3.98, 0.5, 0.03, 0.2935),
      (2.0, 40.0, 0.4, 0.4, 0.45),
      (2.0, 60.0, 0.1, 0.0, 0.35),
      (2.0, 30.0, 0.5, 0.0, 0.62),
    ]) {
      // The page in [paper] on both sides, with shadows at [opacity].
      PageTurnPainter painter(ui.Image paper, double opacity) =>
          PageTurnPainter(
            image: paper,
            backImage: paper,
            progress: progress,
            direction: PageTurnDirection.forward,
            edge: PageTurnEdge.left,
            style: PageTurnStyle(
              shadowOpacity: opacity,
              shadowBlurRadius: 0,
              lampDistanceFromPage: lamp,
            ),
            completionAngle: 180,
            fingerStart: fingerStart,
            leanAngle: leanAngle,
            fingerAcross: fingerAcross,
          );
      final covered = footprint(
        await drawnOnWhite(painter(black, 0), page),
        2 * length.toInt(),
      );
      final pixels = await drawnOnWhite(painter(white, 0.9), page);
      final slices = LeanSlices(
        leanAngle: leanAngle,
        fingerAcross: fingerAcross,
        fingerStart: fingerStart,
        directions: sideView(
          progress,
          completionAngle: 180,
          fingerStart: fingerStart,
        ).directions,
        width: width,
      );
      final reason =
          'lamp $lamp, leaned $leanAngle° at $fingerAcross, '
          '$fingerStart, progress $progress';
      for (var row = 3; row < page.height; row += 9) {
        // The stretches in the row and a pixel and a half either side of
        // it: a pixel is judged where all three agree on it, away from
        // their ends, the surfaces' ends and the hinge.
        final rows = [
          for (final off in const [-1.5, 0.0, 1.5])
            castInRow(slices, lamp, (row + 0.5 + off) / length),
        ];
        final ends = [
          -1.0,
          0.0,
          1.0,
          for (final cast in rows)
            for (final (a, b) in cast) ...[a, b],
        ];
        for (var column = 0; column < 2 * length; column++) {
          final k = row * 2 * length.toInt() + column;
          final along = (column - length + 0.5) / length;
          if (covered[k] ||
              ends.any((end) => (along - end).abs() * length < 1.5)) {
            continue;
          }
          final shadowed = [
            for (final cast in rows)
              cast.any((c) => c.$1 < along && along < c.$2),
          ];
          if (shadowed.toSet().length > 1) continue;
          expect(
            pixels[k],
            closeTo(shadowed.first ? 255 * (1 - darkness) : 255, 1.5),
            reason: '$reason: row $row, column $column',
          );
        }
      }
    }
    white.dispose();
    black.dispose();
  });

  test('the shadow under the page is softened as a BoxShadow of the blur '
      'radius is', () async {
    // A straight turn's shadow on the stack ends in a straight line across
    // the page; blurred, its darkness falls across that line as a Gaussian
    // edge does, 50% on it and from 90% to 10% over 2.563 sigmas.
    const page = Size(534, 540);
    const length = 534.0, width = 540 / 534;
    // The shadow is its colour at 60% of the opacity.
    const darkness = 0.9 * 0.6;
    final white = await plainImage(Colors.white);
    final slices = LeanSlices(
      leanAngle: 0,
      fingerAcross: 0.5,
      fingerStart: 0,
      directions: sideView(0.3, completionAngle: 180).directions,
      width: width,
    );
    final end = castInRow(
      slices,
      2,
      width / 2,
    ).map((c) => c.$2).reduce(math.max);
    for (final radius in const [10.0, 20.0]) {
      final pixels = await drawnOnWhite(
        PageTurnPainter(
          image: white,
          progress: 0.3,
          direction: PageTurnDirection.forward,
          edge: PageTurnEdge.left,
          style: PageTurnStyle(shadowBlurRadius: radius),
          completionAngle: 180,
        ),
        page,
      );
      final row = page.height.toInt() ~/ 2;
      double shareAt(double along) {
        final column = (length + along).round();
        return (255 - pixels[row * 2 * length.toInt() + column]) /
            (255 * darkness);
      }

      final sigma = Shadow.convertRadiusToSigma(radius);
      final edge = end * length;
      expect(shareAt(edge), closeTo(0.5, 0.06), reason: 'radius $radius');
      var ninety = edge, ten = edge;
      while (shareAt(ninety) < 0.9) {
        ninety--;
      }
      while (shareAt(ten) > 0.1) {
        ten++;
      }
      expect(ten - ninety, closeTo(2.563 * sigma, 2), reason: 'radius $radius');
    }
    white.dispose();
  });

  test('where paper lies over paper, its shadow is drawn once: nothing is '
      'drawn darker than the shadow\'s opacity', () async {
    // White paper on white, the shadow at half opacity: no pixel darker than
    // half way to black, wherever the page's shadows and shading fall
    // together.
    final image = await plainImage(Colors.white);
    for (final (completionAngle, leanAngle, progress) in const [
      (360.0, 0.0, 0.55),
      (360.0, 0.0, 0.7),
      (180.0, 45.0, 0.45),
      (270.0, -60.0, 0.5),
      (360.0, 30.0, 0.4),
      (270.0, -45.0, 0.65),
      (360.0, -45.0, 0.6),
    ]) {
      final pixels = await drawnOnWhite(
        PageTurnPainter(
          image: image,
          progress: progress,
          direction: PageTurnDirection.forward,
          edge: PageTurnEdge.left,
          style: const PageTurnStyle(shadowOpacity: 0.5, segments: 100),
          completionAngle: completionAngle,
          leanAngle: leanAngle,
          fingerAcross: 0,
        ),
        const Size(300, 200),
      );
      expect(
        pixels.reduce(math.min),
        greaterThanOrEqualTo(255 * 0.5 - 1),
        reason: '$completionAngle° leaned $leanAngle° at $progress',
      );
    }
    image.dispose();
  });

  test('the shadow on the stack is whole: its soft edge meets its dark part, '
      'and no point within it is left out', () async {
    // A pixel left out shows the white under it among shadowed pixels all
    // round it.
    final image = await plainImage(Colors.white);
    for (final (leanAngle, progress) in const [
      (0.0, 0.35),
      (45.0, 0.35),
      (-80.0, 0.4),
      (80.0, 0.4),
    ]) {
      const page = Size(534, 540);
      final pixels = await drawnOnWhite(
        PageTurnPainter(
          image: image,
          progress: progress,
          direction: PageTurnDirection.forward,
          edge: PageTurnEdge.left,
          style: const PageTurnStyle(),
          completionAngle: 180,
          leanAngle: leanAngle,
          fingerAcross: 0,
        ),
        page,
      );
      const width = 2 * 534, height = 540;
      final leftOut = <(int, int)>[];
      for (var y = 1; y + 1 < height; y++) {
        for (var x = 1; x + 1 < width; x++) {
          if (pixels[y * width + x] < 255) continue;
          var shadowedAround = true;
          for (var dy = -1; dy <= 1 && shadowedAround; dy++) {
            for (var dx = -1; dx <= 1 && shadowedAround; dx++) {
              if (dx == 0 && dy == 0) continue;
              shadowedAround = pixels[(y + dy) * width + x + dx] < 240;
            }
          }
          if (shadowedAround) leftOut.add((x - 534, y));
        }
      }
      expect(leftOut, isEmpty, reason: 'leaned $leanAngle° at $progress');
    }
    image.dispose();
  });
}
