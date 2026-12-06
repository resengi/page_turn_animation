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
Future<List<double>> drawnOnWhite(CustomPainter painter, Size page) async {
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
  CustomPainter painter,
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

/// Paints the shadows [painter] casts on the surfaces under its page without
/// the page, so that they show whole.
class ShadowsOf extends CustomPainter {
  ShadowsOf(this.painter);

  final PageTurnPainter painter;

  @override
  void paint(Canvas canvas, Size size) =>
      painter.paint(_InsideSaves(canvas), size);

  @override
  bool shouldRepaint(ShadowsOf oldDelegate) => true;
}

/// Passes on to [_canvas] what a [PageTurnPainter] draws inside a save: each
/// surface's shadow, clipped to the surface. The page is drawn outside any,
/// which this relies on: a page drawn inside a save would show here, and
/// fail the shadow tests.
class _InsideSaves implements Canvas {
  _InsideSaves(this._canvas);

  final Canvas _canvas;
  var _saves = 0;

  @override
  void save() {
    _saves++;
    _canvas.save();
  }

  @override
  void saveLayer(Rect? bounds, Paint paint) {
    _saves++;
    _canvas.saveLayer(bounds, paint);
  }

  @override
  void restore() {
    _saves--;
    _canvas.restore();
  }

  @override
  void clipRect(
    Rect rect, {
    ui.ClipOp clipOp = ui.ClipOp.intersect,
    bool doAntiAlias = true,
  }) => _canvas.clipRect(rect, clipOp: clipOp, doAntiAlias: doAntiAlias);

  @override
  void clipPath(Path path, {bool doAntiAlias = true}) =>
      _canvas.clipPath(path, doAntiAlias: doAntiAlias);

  @override
  void drawVertices(ui.Vertices vertices, BlendMode blendMode, Paint paint) {
    if (_saves > 0) _canvas.drawVertices(vertices, blendMode, paint);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// An image the size of [page], a pixel a logical pixel: [colour] over the
/// rectangle [paper] of it and see-through over the rest.
Future<ui.Image> partImage(Color colour, Size page, Rect paper) {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(paper, Paint()..color = colour);
  return recordedImage(recorder, page.width.toInt(), page.height.toInt());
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
/// level: the paper above the level, each slice's piece in the row as the
/// stretch of the level its shadow covers, how far along it from the hinge
/// (beyond the hinge, back from it), in page lengths. The page has paper over
/// the part [paper] of it: from its left to its right of the way along the
/// page from the hinge, and from its top to its bottom of the way across.
/// [includes] selects the slices with paper.
List<(double, double)> castInRow(
  LeanSlices slices,
  double height,
  double across, {
  Rect paper = const Rect.fromLTRB(0, 0, 1, 1),
  bool Function(int)? includes,
}) {
  final cast = <(double, double)>[];
  for (var j = 0; j < slices.n; j++) {
    if (includes != null && !includes(j)) continue;
    final corners = [
      (double a, double s) => s - paper.left,
      (double a, double s) => paper.right - s,
      (double a, double s) => a - paper.top * slices.width,
      (double a, double s) => paper.bottom * slices.width - a,
    ].fold(sliceCorners(slices, j), cutFlat);
    final points = [for (final (a, s) in corners) slices.position(a, s)];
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

/// Whether a lamp [height] page lengths over the hinge sees the back of slice
/// [j] of the page folded by [slices] in the row [across] the page, rather
/// than its front.
bool litBackInRow(LeanSlices slices, int j, double across, double height) {
  // The slice is flat: its normal is that of the plane its corners are laid
  // in, toward its front, which faces the way they run round it on the flat
  // page. It is taken from the corners furthest from lying in a line.
  final corners = sliceCorners(slices, j);
  final points = [for (final (a, s) in corners) slices.position(a, s)];
  final (a0, s0) = corners.first;
  final (x0, y0, z0) = points.first;
  var (nx, ny, nz) = (0.0, 0.0, 0.0);
  var widest = 0.0;
  for (var k = 1; k + 1 < corners.length; k++) {
    final ((a1, s1), (a2, s2)) = (corners[k], corners[k + 1]);
    final flat = (a1 - a0) * (s2 - s0) - (s1 - s0) * (a2 - a0);
    if (flat.abs() <= widest) continue;
    widest = flat.abs();
    final ((x1, y1, z1), (x2, y2, z2)) = (points[k], points[k + 1]);
    final (ux, uy, uz) = (x1 - x0, y1 - y0, z1 - z0);
    final (vx, vy, vz) = (x2 - x0, y2 - y0, z2 - z0);
    (nx, ny, nz) = (
      (uy * vz - uz * vy) / flat,
      (uz * vx - ux * vz) / flat,
      (ux * vy - uy * vx) / flat,
    );
  }
  // The slice's paper in the row is at points (across, y, z) of its plane,
  // where nx·(across − x0) + ny·(y − y0) + nz·(z − z0) = 0 for a corner
  // (x0, y0, z0). The way from such a point to the lamp's line, (0, −y,
  // height − z), is toward the front by −ny·y + nz·(height − z), which the
  // plane makes the same at each of them.
  return -ny * y0 + nz * (height - z0) + nx * (across - x0) < 0;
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

  test('where its image is see-through the page has no paper: nothing of it '
      'is drawn, not its shading, the plain colour of its reverse or its '
      'shadow', () async {
    // A page 300 by 200 hinged at the left turning 180°. As the page rises it
    // is seen bigger than its place, into the rows above and below, where no
    // shadow falls: an opaque page is drawn there, shaded on its front and
    // grey on its reverse. A page whose image is see-through all over leaves
    // every pixel white.
    const page = Size(300, 200), margin = 40.0;
    final opaque = await plainImage(Colors.white);
    final seeThrough = await plainImage(const Color(0x00000000));
    addTearDown(() {
      opaque.dispose();
      seeThrough.dispose();
    });
    for (final (progress, leanAngle) in const [
      (0.3, 0.0),
      (0.5, 30.0),
      (0.7, 0.0),
    ]) {
      Future<({List<double> pixels, int width})> drawn(ui.Image image) =>
          drawnInMargin(
            PageTurnPainter(
              image: image,
              progress: progress,
              direction: PageTurnDirection.forward,
              edge: PageTurnEdge.left,
              style: const PageTurnStyle(backgroundColor: Colors.grey),
              completionAngle: 180,
              leanAngle: leanAngle,
              fingerAcross: 0,
            ),
            page,
            margin,
          );

      final reason = 'leaned $leanAngle° at $progress';
      final (:pixels, :width) = await drawn(opaque);
      // How many pixels above and below the page's rows are drawn on.
      var drawnBeside = 0;
      for (var k = 0; k < pixels.length; k++) {
        final row = k ~/ width;
        if (row >= margin && row < margin + page.height) continue;
        if (pixels[k] != 255) drawnBeside++;
      }
      expect(drawnBeside, greaterThan(0), reason: reason);
      expect(
        (await drawn(seeThrough)).pixels.reduce(math.min),
        255,
        reason: reason,
      );
    }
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

    // Only the page: its image laid over its triangles, and on its plain
    // reverse the plain colour where the image has paper.
    final without = TestRecordingCanvas();
    painter(0).paint(without, const Size(300, 200));
    final drawn = [for (final call in without.invocations) call.invocation];
    expect(drawn, isNotEmpty);
    expect(drawn.map((call) => call.memberName).toSet(), {#drawVertices});
    expect(drawn.map((call) => call.positionalArguments[1]).toSet(), {
      BlendMode.srcOver,
      BlendMode.dstIn,
    });

    // With shadows: first the shadow on the stack, clipped to the stack's
    // rectangle: the triangles cast, kept where the image has paper, in a
    // layer drawn blurred at the shadow's opacity, 60% of the style's. Then
    // the same page in as many drawings, each with its shading's colours
    // over its image where the image has paper, or on the plain reverse the
    // shaded colours there.
    final withShadows = TestRecordingCanvas();
    painter(0.9).paint(withShadows, const Size(300, 200));
    final calls = [for (final call in withShadows.invocations) call.invocation];
    expect(calls.take(6).map((call) => call.memberName), [
      #save,
      #clipRect,
      #saveLayer,
      #drawVertices,
      #restore,
      #restore,
    ]);
    final layer = calls[2].positionalArguments[1] as Paint;
    expect(layer.imageFilter, isNotNull);
    expect(layer.color.a, closeTo(0.9 * 0.6, 1e-6));
    expect(calls[3].positionalArguments[1], BlendMode.dstIn);
    final page = calls.skip(6).toList();
    expect(page, hasLength(drawn.length));
    for (final call in page) {
      expect(call.memberName, #drawVertices);
      expect(
        call.positionalArguments[1],
        isIn([BlendMode.dstATop, BlendMode.dstIn]),
      );
    }
    image.dispose();
  });

  test(
    'the shadow on each surface is drawn once for each side\'s image it '
    'takes, however the sides facing the lamp take turns over the page',
    () async {
      final front = await plainImage(Colors.white);
      final back = await plainImage(Colors.black);
      var bothSides = false;
      for (var step = 1; step < 20; step++) {
        final canvas = TestRecordingCanvas();
        PageTurnPainter(
          image: front,
          backImage: back,
          progress: step / 20,
          direction: PageTurnDirection.forward,
          edge: PageTurnEdge.left,
          style: const PageTurnStyle(),
          leanAngle: 30,
          fingerAcross: 0.3,
        ).paint(canvas, const Size(400, 560));
        // A surface's shadow is the drawing in its layer: the image each draw
        // takes is its paint's shader.
        List<Object?>? layer;
        for (final call in canvas.invocations.map((call) => call.invocation)) {
          switch (call.memberName) {
            case #saveLayer:
              layer = [];
            case #drawVertices when layer != null:
              layer.add((call.positionalArguments[2] as Paint).shader);
            case #restore when layer != null:
              expect(layer.toSet(), hasLength(layer.length), reason: '$step');
              if (layer.length == 2) bothSides = true;
              layer = null;
          }
        }
      }
      expect(bothSides, isTrue);
      front.dispose();
      back.dispose();
    },
  );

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

  // Expects the sharp shadow under a page with paper over the part [paper] of
  // it ([castInRow]) on its [front], its [back] or both, its images
  // see-through over the rest, to be where the lamp casts that paper, in one
  // darkness: in each row, each slice's paper on its side facing the lamp.
  Future<void> expectSharpShadowWhereCast(
    Rect paper, {
    bool front = true,
    bool back = true,
  }) async {
    // In each row the lamp's light stays within the row, so each slice's
    // piece of paper there casts its shadow on a stretch of the level from
    // the lamp, exactly. The shadow drawn, sharp, is those
    // stretches: away from their ends, which the drawing places to within
    // a pixel, every pixel the page does not cover is either the shadow's
    // one darkness or white.
    const page = Size(534, 540);
    const length = 534.0, width = 540 / 534;
    // Each side's image in a colour, see-through on a side without paper:
    // the back's runs from the page's far end.
    Future<List<ui.Image>> sides(Color colour) async => [
      for (final (hasPaper, from, to) in [
        (front, paper.left, paper.right),
        (back, 1 - paper.right, 1 - paper.left),
      ])
        await partImage(
          colour,
          page,
          hasPaper
              ? Rect.fromLTRB(
                  from * page.width,
                  paper.top * page.height,
                  to * page.width,
                  paper.bottom * page.height,
                )
              : Rect.zero,
        ),
    ];
    final white = await sides(Colors.white), black = await sides(Colors.black);
    // The shadow is its colour at 60% of the opacity.
    const darkness = 0.9 * 0.6;
    // The pixels judged in shadow, and the sides each slice is lit on in the
    // rows judged.
    var judgedShadow = 0;
    var leanedSliceLitEachSide = false;
    final litSides = <int, Set<bool>>{};
    for (final (lamp, leanAngle, fingerAcross, fingerStart, progress) in const [
      (2.0, 0.0, 0.5, 0.0, 0.0),
      (2.0, 0.0, 0.5, 0.0, 0.3),
      (2.0, 0.0, 0.5, 0.0, 0.62),
      (1.3, 0.0, 0.5, 0.0, 0.3),
      (1.3, 0.0, 0.5, 0.0, 0.62),
      (2.0, 28.97, 0.3, 0.05, 0.31),
      (2.0, 3.98, 0.5, 0.03, 0.2935),
      (2.0, 40.0, 0.4, 0.4, 0.45),
      (2.0, 60.0, 0.1, 0.0, 0.35),
      (2.0, 30.0, 0.5, 0.0, 0.62),
      (2.0, -28.97, 0.3, 0.05, 0.31),
      (2.0, -40.0, 0.4, 0.4, 0.45),
      (2.0, -30.0, 0.5, 0.0, 0.62),
    ]) {
      // The page in [paper] on both sides, with shadows at [opacity].
      PageTurnPainter painter(List<ui.Image> paper, double opacity) =>
          PageTurnPainter(
            image: paper.first,
            backImage: paper.last,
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
      // A page leaned toward the hinge's start is the page leaned as far
      // toward its far end, held as far from it, seen mirrored: its rows and
      // its paper run the other way across it.
      final mirrored = leanAngle < 0;
      final slices = LeanSlices(
        leanAngle: leanAngle.abs(),
        fingerAcross: mirrored ? 1 - fingerAcross : fingerAcross,
        fingerStart: fingerStart,
        directions: sideView(
          progress,
          completionAngle: 180,
          fingerStart: fingerStart,
        ).directions,
        width: width,
      );
      final laidPaper = mirrored
          ? Rect.fromLTRB(
              paper.left,
              1 - paper.bottom,
              paper.right,
              1 - paper.top,
            )
          : paper;
      // The stretches the lamp casts the paper onto in the row [across] the
      // view: that of each slice's side facing the lamp in the row.
      List<(double, double)> castOnto(double across) {
        final inRow = mirrored ? width - across : across;
        return castInRow(
          slices,
          lamp,
          inRow,
          paper: laidPaper,
          includes: front && back
              ? null
              : (j) {
                  final litBack = litBackInRow(slices, j, inRow, lamp);
                  (litSides[j] ??= {}).add(litBack);
                  return litBack ? back : front;
                },
        );
      }

      final reason =
          'lamp $lamp, leaned $leanAngle° at $fingerAcross, '
          '$fingerStart, progress $progress';
      for (var row = 3; row < page.height; row += 9) {
        // The stretches in the row and a pixel and a half either side of
        // it: a pixel is judged where all three agree on it, away from
        // their ends, the surfaces' ends and the hinge.
        final rows = [
          for (final off in const [-1.5, 0.0, 1.5])
            castOnto((row + 0.5 + off) / length),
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
          if (shadowed.first) judgedShadow++;
          expect(
            pixels[k],
            closeTo(shadowed.first ? 255 * (1 - darkness) : 255, 1.5),
            reason: '$reason: row $row, column $column',
          );
        }
      }
      if (leanAngle != 0 && litSides.values.any((lit) => lit.length == 2)) {
        leanedSliceLitEachSide = true;
      }
      litSides.clear();
    }
    for (final image in white.followedBy(black)) {
      image.dispose();
    }
    expect(judgedShadow, greaterThan(0));
    // With paper on one side, a leaned slice is judged lit on its front in
    // some rows and on its back in others.
    if (!(front && back)) expect(leanedSliceLitEachSide, isTrue);
  }

  test(
    'the sharp shadow under the page is where the lamp casts the paper, '
    'row by row, in one darkness: the opacity\'s set share',
    () => expectSharpShadowWhereCast(const Rect.fromLTRB(0, 0, 1, 1)),
  );

  test(
    'the paper casting the shadow is the paper the page\'s image has: the '
    'sharp shadow of a page with an image see-through but for a part of it '
    'is where the lamp casts that part',
    () => expectSharpShadowWhereCast(const Rect.fromLTRB(0, 0.1, 0.6, 0.7)),
  );

  test('each part of the page casts the paper on its side facing the lamp, '
      'straight or leaned either way: the sharp shadow of a page with paper '
      'on its front alone, or its back alone, is where the lamp casts the '
      'paper of the parts whose side with paper faces it', () async {
    await expectSharpShadowWhereCast(
      const Rect.fromLTRB(0, 0, 1, 1),
      back: false,
    );
    await expectSharpShadowWhereCast(
      const Rect.fromLTRB(0, 0, 1, 1),
      front: false,
    );
  });

  test('with shadowBeyondPage the shadow under the page falls beyond the '
      'page\'s own area, past the sides of both surfaces and past the far end '
      'of the stack\'s top, and without it nowhere there', () async {
    // The shadows alone of a page 300 by 200 hinged at the left turning
    // 180°, on a canvas reaching 40 pixels past the two surfaces on every
    // side. At a progress of 0.2 all the paper is over the stack and the lamp
    // casts its free edge past the page's far end; at 0.4 some of it is over
    // the surface beyond the hinge and none is cast that far.
    const page = Size(300, 200), margin = 40.0;
    final image = await plainImage(Colors.white);
    for (final (progress, pastFarEnd, overLanding) in const [
      (0.2, true, false),
      (0.4, false, true),
    ]) {
      for (final beyondPage in const [false, true]) {
        final (:pixels, :width) = await drawnInMargin(
          ShadowsOf(
            PageTurnPainter(
              image: image,
              progress: progress,
              direction: PageTurnDirection.forward,
              edge: PageTurnEdge.left,
              style: PageTurnStyle(shadowBeyondPage: beyondPage),
              completionAngle: 180,
            ),
          ),
          page,
          margin,
        );
        // How many pixels the shadow darkens on the landing surface, beside
        // each surface, and past each one's far end.
        var onLanding = 0, besideLanding = 0, pastLanding = 0;
        var besideStack = 0, pastStack = 0;
        for (var k = 0; k < pixels.length; k++) {
          if (pixels[k] == 255) continue;
          final x = k % width - page.width - margin, y = k ~/ width - margin;
          final beside = y < 0 || y >= page.height;
          if (x >= page.width) {
            pastStack++;
          } else if (x < -page.width) {
            pastLanding++;
          } else if (x < 0) {
            beside ? besideLanding++ : onLanding++;
          } else if (beside) {
            besideStack++;
          }
        }
        final reason = 'shadowBeyondPage $beyondPage at $progress';
        expect(onLanding > 0, overLanding, reason: reason);
        expect(besideLanding > 0, beyondPage && overLanding, reason: reason);
        expect(pastLanding, 0, reason: reason);
        expect(besideStack > 0, beyondPage, reason: reason);
        expect(pastStack > 0, beyondPage && pastFarEnd, reason: reason);
      }
    }
    image.dispose();
  });

  test('an internal transparent hole contributes no sharp shadow', () async {
    const page = Size(600, 400);
    const length = 600.0, width = 400 / 600;
    const progress = 0.2;
    const hole = Rect.fromLTWH(180, 120, 240, 160);
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & page)
        ..addRect(hole),
      Paint()..color = Colors.white,
    );
    final image = await recordedImage(recorder, 600, 400);
    addTearDown(image.dispose);
    final slices = LeanSlices(
      leanAngle: 0,
      fingerAcross: 0.5,
      fingerStart: 0,
      directions: sideView(progress, completionAngle: 180).directions,
      width: width,
    );
    final pixels = await drawnOnWhite(
      ShadowsOf(
        PageTurnPainter(
          image: image,
          progress: progress,
          direction: PageTurnDirection.forward,
          edge: PageTurnEdge.left,
          style: const PageTurnStyle(shadowBlurRadius: 0),
          completionAngle: 180,
        ),
      ),
      page,
    );
    // In the middle row, paper exists only before and after the hole.
    final cast = [
      for (final paper in const [
        Rect.fromLTRB(0, 0, 0.3, 1),
        Rect.fromLTRB(0.7, 0, 1, 1),
      ])
        ...castInRow(slices, 2, width / 2, paper: paper),
    ];
    final full = castInRow(slices, 2, width / 2);
    final ends = [
      -1.0,
      0.0,
      1.0,
      for (final (a, b) in cast) ...[a, b],
    ];
    var throughHole = 0;
    for (var column = 0; column < 2 * length; column++) {
      final along = (column - length + 0.5) / length;
      if (ends.any((end) => (along - end).abs() * length < 1.5)) continue;
      final shadowed = cast.any((c) => c.$1 < along && along < c.$2);
      if (!shadowed && full.any((c) => c.$1 < along && along < c.$2)) {
        throughHole++;
      }
      expect(
        pixels[200 * 1200 + column],
        closeTo(shadowed ? 255 * (1 - 0.9 * 0.6) : 255, 1.5),
        reason: 'column $column',
      );
    }
    expect(throughHole, greaterThan(0));
  });

  test('paper stops as much of the light as its image is opaque: through '
      'half see-through paper the shadow is half as dark, and through two '
      'such papers three quarters', () async {
    // The shadows alone of a straight 180° turn, sharp, in the row across
    // the page's middle: where the lamp casts the paper there once, the
    // shadow has the image's opacity of its darkness, and where it casts it
    // n times over, what n such papers one behind another stop.
    const page = Size(534, 540);
    const length = 534.0, width = 540 / 534;
    // The shadow is its colour at 60% of the opacity.
    const darkness = 0.9 * 0.6;
    const opacity = 0x80 / 0xFF;
    final image = await plainImage(const Color(0x80FFFFFF));
    addTearDown(image.dispose);
    final counts = <int>{};
    for (final progress in const [0.35, 0.62]) {
      final pixels = await drawnOnWhite(
        ShadowsOf(
          PageTurnPainter(
            image: image,
            progress: progress,
            direction: PageTurnDirection.forward,
            edge: PageTurnEdge.left,
            style: const PageTurnStyle(shadowBlurRadius: 0),
            completionAngle: 180,
          ),
        ),
        page,
      );
      final cast = castInRow(
        LeanSlices(
          leanAngle: 0,
          fingerAcross: 0.5,
          fingerStart: 0,
          directions: sideView(progress, completionAngle: 180).directions,
          width: width,
        ),
        2,
        width / 2,
      );
      final ends = [
        -1.0,
        0.0,
        1.0,
        for (final (a, b) in cast) ...[a, b],
      ];
      final row = page.height.toInt() ~/ 2;
      for (var column = 0; column < 2 * length; column++) {
        final along = (column - length + 0.5) / length;
        if (ends.any((end) => (along - end).abs() * length < 1.5)) continue;
        final count = cast.where((c) => c.$1 < along && along < c.$2).length;
        counts.add(count);
        expect(
          pixels[row * 2 * length.toInt() + column],
          closeTo(255 * (1 - darkness * (1 - math.pow(1 - opacity, count))), 2),
          reason: 'progress $progress, column $column: cast $count times',
        );
      }
    }
    expect(counts, containsAll([0, 1, 2]));
  });

  test('on every edge and leaned either way, the shadow of a page with paper '
      'over a part of it only is where the lamp casts that part', () async {
    // The paper is a patch off the page's middle both ways, high over the
    // stack in a 180° turn, so the lamp casts all of it within the stack's
    // top. The page's shadows alone, sharp, are the patch's: their bounds
    // are those of the patch's points as the lamp casts them, to within a
    // pixel and a half.
    const length = 300.0, width = 200 / 300;
    const lamp = 2.0, progress = 0.3, fingerAcross = 0.3;
    // The patch: from its left to its right of the way along the page from
    // the hinge, and from its top to its bottom of the way across.
    const patch = Rect.fromLTRB(0.45, 0.1, 0.75, 0.4);
    for (final edge in PageTurnEdge.values) {
      final page = edge.isVerticalAxis
          ? const Size(200, length)
          : const Size(length, 200);
      // The page's image as it lies flat on the stack.
      final image = await partImage(
        Colors.white,
        page,
        Rect.fromPoints(
          seenOnCanvas((patch.top * width, patch.left, 0), page, edge),
          seenOnCanvas((patch.bottom * width, patch.right, 0), page, edge),
        ),
      );
      for (final leanAngle in const [0.0, 30.0, -30.0]) {
        // A page leaned toward the hinge's start is the page leaned as far
        // toward its far end, held as far from it, seen mirrored.
        final mirrored = leanAngle < 0;
        final slices = LeanSlices(
          leanAngle: leanAngle.abs(),
          fingerAcross: mirrored ? 1 - fingerAcross : fingerAcross,
          fingerStart: 0,
          directions: sideView(progress, completionAngle: 180).directions,
          width: width,
        );
        final reason = '${edge.name}, leaned $leanAngle°';
        Rect? cast;
        const steps = 24;
        for (var i = 0; i <= steps; i++) {
          for (var j = 0; j <= steps; j++) {
            final across = (patch.top + patch.height * i / steps) * width;
            final (x, y, z) = slices.position(
              mirrored ? width - across : across,
              patch.left + patch.width * j / steps,
            );
            expect(y > 0 && z > 0.05, isTrue, reason: reason);
            final at = seenOnCanvas(
              (x, lamp * y / (lamp - z), 0),
              page,
              edge,
              mirrored: mirrored,
            );
            cast = (cast ?? at & Size.zero).expandToInclude(at & Size.zero);
          }
        }
        expect(
          cast!.inflate(2).intersect(Offset.zero & page),
          cast.inflate(2),
          reason: reason,
        );
        final drawn = await Drawn.of(
          ShadowsOf(
            PageTurnPainter(
              image: image,
              progress: progress,
              direction: PageTurnDirection.forward,
              edge: edge,
              style: const PageTurnStyle(
                shadowBlurRadius: 0,
                lampDistanceFromPage: lamp,
              ),
              completionAngle: 180,
              leanAngle: leanAngle,
              fingerAcross: fingerAcross,
            ),
          ),
          page,
          background: Colors.white,
        );
        Rect? shadowed;
        for (var y = -page.height; y < 2 * page.height; y++) {
          for (var x = -page.width; x < 2 * page.width; x++) {
            if (drawn.at(x, y) == Colors.white) continue;
            final pixel = Rect.fromLTWH(x, y, 1, 1);
            shadowed = (shadowed ?? pixel).expandToInclude(pixel);
          }
        }
        expect(shadowed, isNotNull, reason: reason);
        for (final (drawn, expected) in [
          (shadowed!.left, cast.left),
          (shadowed.top, cast.top),
          (shadowed.right, cast.right),
          (shadowed.bottom, cast.bottom),
        ]) {
          expect(drawn, closeTo(expected, 1.5), reason: reason);
        }
      }
      image.dispose();
    }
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

  test('blur softens the shadow of paper near the surface: lighter than the '
      'sharp shadow, and fading toward its edges', () async {
    const page = Size(40, 120);
    final image = await plainImage(Colors.white);
    addTearDown(image.dispose);
    final shadows = <({double darkest, double lightest})>[];
    for (final radius in const [0.0, 40.0]) {
      final pixels = await drawnOnWhite(
        ShadowsOf(
          PageTurnPainter(
            image: image,
            progress: 0.2,
            direction: PageTurnDirection.forward,
            edge: PageTurnEdge.left,
            style: PageTurnStyle(shadowBlurRadius: radius),
            completionAngle: 180,
          ),
        ),
        page,
      );
      final shaded = pixels.where((pixel) => pixel < 255);
      shadows.add((
        darkest: shaded.reduce(math.min),
        lightest: shaded.reduce(math.max),
      ));
    }
    final [sharp, blurred] = shadows;
    expect(sharp.lightest, sharp.darkest);
    expect(blurred.darkest, greaterThan(sharp.darkest));
    expect(blurred.lightest, greaterThan(blurred.darkest));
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
