import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:page_turn_animation/page_turn_animation.dart';
import 'package:page_turn_animation/src/page_turn_constants.dart';
import 'package:page_turn_animation/src/page_turn_lean.dart';
import 'package:page_turn_animation/src/page_turn_painter.dart';

import 'colors.dart';
import 'drawing_support.dart';

void main() {
  test('the image is laid within two pixels of where the camera sees each '
      'point of the paper, however wide a slice is', () async {
    // Each turn has one slice much wider than the side view's strips: pulled
    // straight along the hinge from its start, the first slice is the whole
    // page; held at the free edge, the last slice holds the page's corner
    // beyond the held spot's line.
    final image = await _whereImage();
    addTearDown(image.dispose);
    const page = Size(256, 256);
    for (final (leanAngle, fingerAcross, wide, progresses) in const [
      (90.0, 0.0, _Widest.first, [0.15, 0.3]),
      (45.0, 0.5, _Widest.last, [0.15]),
      (60.0, 0.8, _Widest.last, [0.15]),
    ]) {
      for (final progress in progresses) {
        final turn = _Turn(
          page: page,
          edge: PageTurnEdge.left,
          completionAngle: 180,
          fingerStart: 0,
          fingerAcross: fingerAcross,
          leanAngle: leanAngle,
          progress: progress,
        );
        final drawn = await Drawn.of(turn.painter(image, image), page);
        var tested = 0;
        for (var a = 0.05; a < 0.96; a += 0.05) {
          for (var s = 0.05; s < 0.96; s += 0.05) {
            final point = turn.at(a, s);
            if (point.slice != wide.of(turn.slices)) continue;
            expect(
              _whereOff(drawn.at(point.seen.dx, point.seen.dy)!, a, s),
              lessThan(2),
              reason: 'lean $leanAngle at $progress, ($a, $s)',
            );
            tested++;
          }
        }
        expect(tested, greaterThan(20), reason: 'lean $leanAngle');
      }
    }
  });

  test('a straight page wider than it is long lays its image within an '
      'eighth of a pixel of where the camera sees it', () async {
    // The image holds its own place across it, in sixteenths of its pixels
    // in red, which starts again every sixteen of them, and in sixteens of
    // them in green, and along it in blue. It is four of its pixels to a
    // logical pixel of the page, drawn at four device pixels to one: each
    // drawn pixel's colour is the place on the image laid there, to a
    // sixty-fourth of a logical pixel. An eighth of a pixel is how far
    // spacing the points further apart than the least spacing may move the
    // image ([PageTurnConstants.perspectiveTolerance]).
    const page = Size(512, 128), scale = 4.0, across = 2048;
    const along = 256;
    final pixels = Uint8List(4 * across * along);
    for (var k = 0; k < across * along; k++) {
      pixels
        ..[4 * k] = k % across * 16 % 256
        ..[4 * k + 1] = k % across ~/ 16
        ..[4 * k + 2] = k ~/ across
        ..[4 * k + 3] = 255;
    }
    final image = await decodedImage(pixels, across, along);
    final back = await plainImage(Colors.black);
    addTearDown(() {
      image.dispose();
      back.dispose();
    });
    for (final progress in [0.15, 0.2, 0.25]) {
      final turn = _Turn(
        page: page,
        edge: PageTurnEdge.top,
        completionAngle: 180,
        fingerStart: 0,
        fingerAcross: 0.5,
        leanAngle: 0,
        progress: progress,
      );
      final recorder = ui.PictureRecorder();
      turn
          .painter(image, back)
          .paint(
            Canvas(recorder)
              ..scale(scale)
              ..translate(page.width, page.height),
            page,
          );
      final drawn = await recordedImage(
        recorder,
        (3 * page.width * scale).round(),
        (3 * page.height * scale).round(),
      );
      final bytes = (await drawn.toByteData())!;
      drawn.dispose();
      final rowLength = (3 * page.width * scale).round();
      var tested = 0;
      for (var a = 0.02; a < turn.width - 0.02; a += 0.025) {
        for (var s = 0.02; s < 0.99; s += 0.025) {
          final point = turn.at(a, s);
          if (point.turnedOver) continue;
          // The device pixel the point is seen in, and the flat point the
          // camera sees at its centre, a step from the point.
          final column = ((point.seen.dx + page.width) * scale).floor();
          final row = ((point.seen.dy + page.height) * scale).floor();
          final at = 4 * (row * rowLength + column);
          // Within two of the image's pixels of where red starts again, the
          // colour drawn blends either side of it.
          if ((a / turn.width * across + 2) % 16 < 4) continue;
          final red = bytes.getUint8(at), green = bytes.getUint8(at + 1);
          if (bytes.getUint8(at + 3) != 255) continue;
          // Paper nearer the camera hides the point, or the camera sees the
          // page's back, which is black: what is drawn there is from
          // elsewhere along the page.
          if ((bytes.getUint8(at + 2) + 0.5 - s * along).abs() > 4) continue;
          const step = 1e-4;
          final alongA = turn.at(a + step, s).seen - point.seen;
          final alongS = turn.at(a, s + step).seen - point.seen;
          final centre =
              Offset(column + 0.5, row + 0.5) / scale -
              Offset(page.width, page.height) -
              point.seen;
          final determinant = alongA.dx * alongS.dy - alongA.dy * alongS.dx;
          final da =
              step *
              (centre.dx * alongS.dy - centre.dy * alongS.dx) /
              determinant;
          // Bilinear sampling lays texel k's colour at k + 0.5.
          final laid = (green * 16 + red / 16 + 0.5) / across * turn.width;
          final off = ((laid - (a + da)) * alongA.distance / step).abs();
          expect(
            off,
            lessThan(1 / 8),
            reason: 'progress $progress at ($a, $s)',
          );
          tested++;
        }
      }
      expect(tested, greaterThan(3000), reason: 'progress $progress');
    }
  });

  test('paper turned past half a turn below the stack\'s top is drawn where '
      'the camera sees it beside the original page', () async {
    // A page turned past half a turn onto a surface that slopes down beside
    // the stack (255°), leaned: paper there lies below the stack's top, seen
    // beside the original page. The page's image is laid on both sides, the
    // back's the other way along the page, so each pixel shows the place on
    // the paper drawn there. The centre of the pixel the camera sees a point
    // in is within half a pixel of it each way, so the image there is within
    // that much paper of the point, and a pixel of the image for sampling.
    const page = Size(377, 317);
    final image = await _whereImage();
    addTearDown(image.dispose);
    final turn = _Turn(
      page: page,
      edge: PageTurnEdge.left,
      completionAngle: 255,
      fingerStart: 0,
      fingerAcross: 0.8,
      leanAngle: 60,
      progress: 0.9,
    );
    final drawn = await Drawn.of(turn.painter(image, image), page);
    final place = (Offset.zero & page).inflate(1);
    var beside = 0;
    for (var a = 0.01; a < turn.width; a += 0.02) {
      for (var s = 0.01; s < 1; s += 0.02) {
        final point = turn.at(a, s);
        if (!point.turnedOver || point.z > 0) continue;
        if (place.contains(point.seen)) continue;
        // How many of the image's pixels the paper there runs through on a
        // pixel of the canvas, along the page and across it.
        const step = 1e-4;
        final alongS = (turn.at(a, s + step).seen - point.seen).distance;
        final alongA = (turn.at(a + step, s).seen - point.seen).distance;
        final perPixel =
            _whereSide * step * math.max(1 / alongS, 1 / turn.width / alongA);
        final face = turn.faceSeenAt(point.seen);
        final colour = drawn.at(point.seen.dx, point.seen.dy);
        final reason = '($a, $s)';
        expect(face, isNotNull, reason: reason);
        expect(colour, isNotNull, reason: reason);
        expect(
          _whereOff(colour!, a / turn.width, face == _Face.back ? 1 - s : s),
          lessThanOrEqualTo(perPixel * math.sqrt1_2 + 1),
          reason: reason,
        );
        beside++;
      }
    }
    expect(beside, greaterThan(1000));
  });

  test('the paper around what the book hides is drawn without holes', () async {
    // Pages turned past half a turn, partly behind the book. In the last,
    // pulled straight along the hinge in a tight curl, triangles beside those
    // the book cuts take the corners it puts on the edges they share, and are
    // drawn fanned from their middles.
    const page = Size(534, 540);
    final front = await plainImage(Colors.amber);
    final back = await plainImage(Colors.teal);
    addTearDown(() {
      front.dispose();
      back.dispose();
    });
    for (final (angle, curl, fingerStart, leanAngle, fingerAcross) in const [
      (300.0, 1.0, 0.3, 89.0, 0.8),
      (300.0, 1.0, 0.3, -60.0, 0.2),
      (330.0, 4.0, 0.05, -90.0, 0.0),
    ]) {
      final style = PageTurnStyle(shadowOpacity: 0, curlIntensity: curl);
      final painter = PageTurnPainter(
        image: front,
        backImage: back,
        progress: 0.75,
        direction: PageTurnDirection.forward,
        edge: PageTurnEdge.left,
        style: style,
        shadowBlurs: PageTurnShadowBlurs(style),
        completionAngle: angle,
        fingerStart: fingerStart,
        fingerAcross: fingerAcross,
        leanAngle: leanAngle,
      );
      expect(
        await _holes(painter, page),
        0,
        reason: 'turned $angle°, lean $leanAngle',
      );
    }
  });

  test('the paper laid on the stack\'s top where its turn would carry it into '
      'the book is drawn without holes', () async {
    // Pulled at 60° and at 45°, a fifth of the way through the turn: the
    // slices toward the free edge would pass below the stack's top within the
    // page, and lie on it instead.
    const page = Size(534, 540);
    final front = await plainImage(Colors.amber);
    final back = await plainImage(Colors.teal);
    addTearDown(() {
      front.dispose();
      back.dispose();
    });
    for (final (leanAngle, fingerAcross) in const [(60.0, 0.65), (45.0, 0.5)]) {
      final slices = _besideTheStack(
        page,
        leanAngle: leanAngle,
        fingerAcross: fingerAcross,
        fingerStart: 0.3,
        progress: 0.2,
      );
      expect(
        [for (var i = 0; i < slices.n; i++) slices.turnsUp(i)],
        contains(true),
        reason: 'lean $leanAngle',
      );
      const style = PageTurnStyle(shadowOpacity: 0);
      final painter = PageTurnPainter(
        image: front,
        backImage: back,
        progress: 0.2,
        direction: PageTurnDirection.forward,
        edge: PageTurnEdge.left,
        style: style,
        shadowBlurs: PageTurnShadowBlurs(style),
        completionAngle: 180,
        fingerStart: 0.3,
        fingerAcross: fingerAcross,
        leanAngle: leanAngle,
      );
      expect(await _holes(painter, page), 0, reason: 'lean $leanAngle');
    }
  });

  test('paper laid on the stack\'s top is shaded on from the paper it was '
      'turned up from where it meets the top, and as flat paper is further '
      'on', () async {
    // A white page, shaded, pulled at three leans in a turn that lands
    // beside the stack: the slices toward the free edge would pass below the
    // stack's top and lie on it instead. Walking along the flat page from
    // the free edge toward the hinge, where paper laid on the top meets paper
    // above it, the shading 0.004 page lengths either side differs by at
    // most 20 of 255 levels. Laid paper at least
    // [PageTurnConstants.foldSoftening] from where it meets the top, with the
    // reach of a triangle of the paper to spare, is drawn as flat paper:
    // white. Only where the paper laid there is what is seen is it tested: an
    // image of where each pixel is shows that.
    const page = Size(534, 540);
    final white = await plainImage(Colors.white);
    final where = await _whereImage();
    addTearDown(() {
      white.dispose();
      where.dispose();
    });
    const step = 0.001, either = 0.004, mostChange = 20;
    const flatFrom =
        PageTurnConstants.foldSoftening +
        2 * PageTurnConstants.slicePointSpacing;
    for (final (leanAngle, fingerAcross, progress) in const [
      (60.0, 0.65, 0.2),
      (40.0, 0.8, 0.25),
      (35.0, 1.0, 0.3),
    ]) {
      final slices = _besideTheStack(
        page,
        leanAngle: leanAngle,
        fingerAcross: fingerAcross,
        fingerStart: 0.3,
        progress: progress,
      );
      PageTurnPainter painter(ui.Image image, double shadowOpacity) {
        final style = PageTurnStyle(shadowOpacity: shadowOpacity);
        return PageTurnPainter(
          image: image,
          backImage: image,
          progress: progress,
          direction: PageTurnDirection.forward,
          edge: PageTurnEdge.left,
          style: style,
          shadowBlurs: PageTurnShadowBlurs(style),
          completionAngle: 180,
          fingerStart: 0.3,
          fingerAcross: fingerAcross,
          leanAngle: leanAngle,
        );
      }

      final shaded = await Drawn.of(painter(white, 0.9), page);
      final placed = await Drawn.of(painter(where, 0), page);

      // The flat point (a, s): its slice, where its paper lies, whether it
      // is laid on the top, and where the camera sees it.
      int slice(double a, double s) =>
          math.min(slices.n - 1, (slices.placeOf(a, s) * slices.n).floor());
      bool laid(double a, double s) {
        final (_, y, z) = slices.position(a, s);
        return slices.turnsUp(slice(a, s)) && LeanSlices.belowTop(y, z);
      }

      Offset seen(double a, double s) => seenOnCanvas(
        laid(a, s)
            ? slices.turnedUp(slice(a, s), slices.position(a, s))
            : slices.position(a, s),
        page,
        PageTurnEdge.left,
      );
      bool shown(double a, double s) {
        final colour = placed.at(seen(a, s).dx, seen(a, s).dy);
        return colour != null && _whereOff(colour, a / slices.width, s) < 2;
      }

      double brightness(double a, double s) {
        final colour = shaded.at(seen(a, s).dx, seen(a, s).dy)!;
        return (colour.r + colour.g + colour.b) * 255 / 3;
      }

      // How far from where its paper meets the top a laid point lies: its
      // depth below the top over the sine of the angle its paper meets it at.
      double fromTop(double a, double s) {
        final (_, _, nz) = slices.normalAt(a, s);
        return -slices.position(a, s).$3 / math.sqrt(1 - nz * nz);
      }

      var meetings = 0, flat = 0;
      for (
        var a = slices.width / 100;
        a < slices.width;
        a += slices.width / 100
      ) {
        var wasLaid = false;
        for (var s = 1 - step / 2; s > 0; s -= step) {
          final isLaid = laid(a, s);
          if (isLaid && fromTop(a, s) >= flatFrom && shown(a, s)) {
            expect(
              brightness(a, s),
              255,
              reason: 'lean $leanAngle, laid at ($a, $s)',
            );
            flat++;
          }
          final (onTop, under) = (s + step + either, s - either);
          if (wasLaid &&
              !isLaid &&
              slices.position(a, s).$3 > 0 &&
              onTop < 1 &&
              laid(a, onTop) &&
              !laid(a, under) &&
              shown(a, onTop) &&
              shown(a, under)) {
            expect(
              (brightness(a, onTop) - brightness(a, under)).abs(),
              lessThanOrEqualTo(mostChange),
              reason: 'lean $leanAngle, meeting at ($a, $s)',
            );
            meetings++;
          }
          wasLaid = isLaid;
        }
      }
      expect(meetings, greaterThan(20), reason: 'lean $leanAngle');
      expect(flat, greaterThan(100), reason: 'lean $leanAngle');
    }
  });

  group('a leaned page is drawn as its slices lay it, the paper nearest the '
      'camera showing', () {
    // With its front amber, its back blue and no shading, each pixel centre
    // shows the side of the paper the camera sees nearest it there
    // ([_Turn.faceSeenAt]), or nothing. A pixel is compared where its four
    // neighbours see the same: within a pixel of where what is seen
    // changes, the drawing's edges fall on either side of a pixel's centre.
    const page = Size(150, 180);
    late ui.Image front, back;
    setUpAll(() async {
      front = await plainImage(Colors.amber);
      back = await plainImage(Colors.blue);
    });
    tearDownAll(() {
      front.dispose();
      back.dispose();
    });

    Future<void> expectDrawnAsSeen(
      List<(PageTurnEdge, double, double, double, double, double)> turns,
    ) async {
      final (columns, rows) = (3 * page.width.round(), 3 * page.height.round());
      for (final (
            edge,
            completionAngle,
            fingerStart,
            fingerAcross,
            leanAngle,
            progress,
          )
          in turns) {
        final which =
            '${edge.name} $completionAngle° from $fingerStart, $fingerAcross '
            'at $leanAngle°, progress $progress';
        final turn = _Turn(
          page: page,
          edge: edge,
          completionAngle: completionAngle,
          fingerStart: fingerStart,
          fingerAcross: fingerAcross,
          leanAngle: leanAngle,
          progress: progress,
          strips: 30,
        );
        // Where paper would be carried into the book, the painter lays it on
        // the stack's top instead; these turns lay none there.
        expect(
          [for (var i = 0; i < turn.slices.n; i++) turn.slices.turnsUp(i)],
          everyElement(isFalse),
          reason: which,
        );
        final drawn = await Drawn.of(turn.painter(front, back), page);
        Offset centre(int column, int row) =>
            Offset(column + 0.5 - page.width, row + 0.5 - page.height);
        final seen = [
          for (var row = 0; row < rows; row++)
            for (var column = 0; column < columns; column++)
              turn.faceSeenAt(centre(column, row)),
        ];
        final wrong = <Offset>[];
        var paper = 0;
        for (var row = 1; row + 1 < rows; row++) {
          for (var column = 1; column + 1 < columns; column++) {
            final k = row * columns + column;
            final face = seen[k];
            if ([
              k - 1,
              k + 1,
              k - columns,
              k + columns,
            ].any((j) => seen[j] != face)) {
              continue;
            }
            if (face != null) paper++;
            final at = centre(column, row);
            final colour = drawn.at(at.dx, at.dy);
            final expected = switch (face) {
              _Face.front => Colors.amber,
              _Face.back => Colors.blue,
              null => null,
            };
            if (colour != expected) wrong.add(at);
          }
        }
        expect(paper, greaterThan(1000), reason: which);
        expect(wrong, isEmpty, reason: which);
      }
    }

    test('where the book hides part of it, late in a turn onto a surface '
        'beside the stack or under it', () async {
      await expectDrawnAsSeen(const [
        (PageTurnEdge.left, 300, 0, 0.8, 60, 0.6),
        (PageTurnEdge.left, 300, 0, 0.8, 60, 0.9),
        (PageTurnEdge.left, 360, 0, 0.8, 60, 0.6),
        (PageTurnEdge.left, 360, 0, 0.8, 60, 0.9),
        (PageTurnEdge.left, 300, 0.3, 0.7, -35, 0.75),
        (PageTurnEdge.left, 360, 0.3, 0.2, 25, 0.75),
      ]);
    });

    test('where it comes over itself: leaned either way, from any finger '
        'start, onto any surface, on every edge', () async {
      await expectDrawnAsSeen(const [
        (PageTurnEdge.left, 180, 0, 0.2, -70, 0.3),
        (PageTurnEdge.left, 240, 0, 0.2, -70, 0.3),
        (PageTurnEdge.left, 240, 0, 0.2, 50, 0.3),
        (PageTurnEdge.left, 300, 0, 0.2, -35, 0.3),
        (PageTurnEdge.left, 360, 0, 0.2, -35, 0.3),
        (PageTurnEdge.left, 180, 0.3, 0.7, 25, 0.5),
        (PageTurnEdge.left, 180, 0.3, 0.7, -35, 0.5),
        (PageTurnEdge.left, 240, 0.3, 0.7, -35, 0.5),
        (PageTurnEdge.left, 240, 0.6, 1, 25, 0.5),
        (PageTurnEdge.right, 180, 0.3, 0.3, 62, 0.47),
        (PageTurnEdge.top, 240, 0.3, 0.7, 25, 0.5),
        (PageTurnEdge.bottom, 300, 0, 0.2, -35, 0.3),
      ]);
    });

    test('as its lean eases out over the last 30% of a turn that ends behind '
        'the stack, to x(2 − x) of it, x the share of that stretch still to '
        'go', () async {
      await expectDrawnAsSeen(const [
        (PageTurnEdge.left, 300, 0, 0.2, 50, 0.9),
        (PageTurnEdge.left, 300, 0, 0.2, 80, 0.9),
        (PageTurnEdge.left, 300, 0.3, 0.7, -70, 0.9),
        (PageTurnEdge.left, 300, 0.6, 1, -35, 0.9),
        (PageTurnEdge.left, 360, 0.3, 1, -16, 0.85),
        (PageTurnEdge.left, 360, 0.3, 0, 8, 0.85),
      ]);
    });
  });

  group('nothing is drawn darker than the shading allows', () {
    // A white page on white: nothing darker than the shading at 0.4 allows.
    const page = Size(317, 377), opacity = 0.4;
    // The shading is never darker than the shadow's colour at 60% of the
    // opacity.
    const floor = 255 * (1 - opacity * 0.6) - 1;
    late ui.Image white;
    setUpAll(() async => white = await plainImage(Colors.white));
    tearDownAll(() => white.dispose());

    Future<void> expectNoDarker(
      List<(double, double, double, double, double)> turns,
    ) async {
      for (final (leanAngle, fingerAcross, fingerStart, completion, progress)
          in turns) {
        const style = PageTurnStyle(shadowOpacity: opacity);
        final drawn = await Drawn.of(
          PageTurnPainter(
            image: white,
            backImage: white,
            progress: progress,
            direction: PageTurnDirection.forward,
            edge: PageTurnEdge.right,
            style: style,
            shadowBlurs: PageTurnShadowBlurs(style),
            completionAngle: completion,
            fingerStart: fingerStart,
            fingerAcross: fingerAcross,
            leanAngle: leanAngle,
          ),
          page,
          background: Colors.white,
        );
        expect(
          drawn.darkest,
          greaterThanOrEqualTo(floor),
          reason:
              'lean $leanAngle across $fingerAcross start $fingerStart '
              '$completion° at $progress',
        );
      }
    }

    test('on a straight turn, where the page comes over itself', () async {
      await expectNoDarker(const [
        (0, 0.5, 0, 180, 0.5),
        (0, 0.5, 0, 270, 0.8),
        (0, 0.5, 0, 360, 0.6),
      ]);
    });

    test('where paper is laid on the stack\'s top, as its turn would carry it '
        'into the book', () async {
      await expectNoDarker(const [
        (-60, 0.35, 0.3, 180, 0.2),
        (45, 0.5, 0.3, 180, 0.2),
      ]);
    });

    test('pulled along the hinge from its end, and just short of it, where '
        'slices are a hair wide', () async {
      // A thousandth of a degree short of along the hinge, triangles of the
      // slices there are so thin on the canvas that, with their corners'
      // colours blended across them, they would come out as dark as black
      // ([PageTurnConstants.leastBlendedThickness]).
      await expectNoDarker(const [
        (90, 0, 0, 360, 0.4),
        (90, 1, 0, 180, 0.4),
        (89.999, 0, 0, 360, 0.8),
        (89.99, 0, 0.3, 360, 0.8),
        (89.9, 0, 0.3, 180, 0.2),
        (-89.9, 1, 0.3, 180, 0.2),
        (-89.999, 0, 0, 180, 0.6),
        (-89.999, 1, 0, 180, 0.52),
      ]);
    });
  });
}

/// How many holes there are in what [painter] draws on a page [page]:
/// drawn at three device pixels to a logical pixel over the page's place, a
/// page's length beyond the hinge and a quarter of the page's width either
/// side of it, the pixels without paper that no way through pixels without
/// paper leads from to the area's edge.
Future<int> _holes(PageTurnPainter painter, Size page) async {
  const scale = 3;
  final area = Rect.fromLTRB(
    -page.width,
    -page.height / 4,
    page.width,
    page.height * 5 / 4,
  );
  final width = (area.width * scale).round();
  final height = (area.height * scale).round();
  final recorder = ui.PictureRecorder();
  painter.paint(
    Canvas(recorder)
      ..scale(scale.toDouble())
      ..translate(-area.left, -area.top),
    page,
  );
  final image = await recordedImage(recorder, width, height);
  final pixels = (await image.toByteData())!;
  image.dispose();
  bool paper(int k) => pixels.getUint8(4 * k + 3) > 0;
  // The pixels without paper reached from the edge, spreading from each to
  // those beside it.
  final reached = Uint8List(width * height);
  final toSpread = <int>[];
  void reach(int k) {
    if (reached[k] == 1 || paper(k)) return;
    reached[k] = 1;
    toSpread.add(k);
  }

  for (var x = 0; x < width; x++) {
    reach(x);
    reach((height - 1) * width + x);
  }
  for (var y = 0; y < height; y++) {
    reach(y * width);
    reach(y * width + width - 1);
  }
  while (toSpread.isNotEmpty) {
    final k = toSpread.removeLast(), x = k % width;
    if (x > 0) reach(k - 1);
    if (x + 1 < width) reach(k + 1);
    if (k >= width) reach(k - width);
    if (k + width < reached.length) reach(k + width);
  }
  var holes = 0;
  for (var k = 0; k < reached.length; k++) {
    if (reached[k] == 0 && !paper(k)) holes++;
  }
  return holes;
}

/// Which slice of a turn is the widest of the ones tested.
enum _Widest {
  first,
  last;

  int of(LeanSlices slices) => this == first ? 0 : slices.n - 1;
}

/// A forward turn of a page [page] in [strips] strips, without shading, as
/// the painter draws it.
///
/// The painter runs a forward turn's progress over the side view only as far
/// as the page stays in sight, [share] of it, and where that is short of the
/// whole, eases a leaned page's lean out over the last 30% of the progress,
/// to [drawnLean]: the lean
/// times x(2 − x), x the share of that stretch still to go. The share is the
/// side view's progress at which it sees every strip end where the painter
/// does at the end of the turn ([PageTurnPainter.paperAlong]): found where
/// the free edge is, stepping back from the end of the side view, and checked
/// at every strip end. A page leaned toward the hinge's start is laid as the
/// page leaned as far toward its far end, held as far from it, and seen
/// [mirrored].
class _Turn {
  _Turn({
    required this.page,
    required this.edge,
    required this.completionAngle,
    required this.fingerStart,
    required this.fingerAcross,
    required this.leanAngle,
    required this.progress,
    this.strips = 100,
  }) {
    length = edge.isVerticalAxis ? page.height : page.width;
    width = (edge.isVerticalAxis ? page.width : page.height) / length;
    share = _shares[(completionAngle, fingerStart, strips)] ??= _share();
    directions = _ends(progress * share).directions;
    final left = math.min(1.0, (1 - progress) / 0.3);
    drawnLean = share < 1 ? leanAngle * left * (2 - left) : leanAngle;
    mirrored = leanAngle <= -1e-4;
    slices = LeanSlices(
      leanAngle: drawnLean.abs(),
      fingerAcross: mirrored ? 1 - fingerAcross : fingerAcross,
      fingerStart: fingerStart,
      directions: directions,
      width: width,
    );
  }

  /// The shares found, by the completion angle, finger start and strips.
  static final _shares = <(double, double, int), double>{};

  final Size page;
  final PageTurnEdge edge;
  final double completionAngle, fingerStart, fingerAcross, leanAngle;
  final double progress;
  final int strips;

  /// The page's length in logical pixels, and its width across in page
  /// lengths.
  late final double length, width;
  late final double share, drawnLean;
  late final bool mirrored;
  late final Float64List directions;
  late final LeanSlices slices;

  PageTurnStyle get _style => PageTurnStyle(shadowOpacity: 0, segments: strips);

  ({Float64List y, Float64List z, Float64List directions}) _ends(double t) =>
      PageTurnPainter.stripEnds(
        t: t,
        curlIntensity: _style.curlIntensity,
        completionAngle: completionAngle,
        fingerStart: fingerStart,
        strips: strips,
      );

  double _share() {
    final painted = [
      for (var k = 0; k <= strips; k++)
        PageTurnPainter.paperAlong(
          progress: 1,
          paperPosition: k / strips,
          pageLength: length,
          style: _style,
          completionAngle: completionAngle,
          fingerStart: fingerStart,
        ),
    ];
    double off(double t, int k) {
      final (:y, :z, directions: _) = _ends(t);
      return seenAlong(y[k], z[k]) - painted[k];
    }

    bool fits(double t) => [
      for (var k = 0; k <= strips; k++) off(t, k),
    ].every((miss) => miss.abs() < 1e-9);
    if (fits(1)) return 1;
    const step = 1 / 512;
    for (var high = 1.0; high > step; high -= step) {
      var low = high - step, top = high;
      final lowSide = off(low, strips).sign;
      if (off(top, strips).sign == lowSide) continue;
      while (top - low > 1e-14) {
        final middle = (low + top) / 2;
        if (off(middle, strips).sign == lowSide) {
          low = middle;
        } else {
          top = middle;
        }
      }
      for (final t in [low, top]) {
        if (fits(t)) return t;
      }
    }
    throw StateError('no progress of the side view draws the turn');
  }

  /// The painter of the turn with the [front] and [back] images.
  PageTurnPainter painter(ui.Image front, ui.Image back) => PageTurnPainter(
    image: front,
    backImage: back,
    progress: progress,
    direction: PageTurnDirection.forward,
    edge: edge,
    style: _style,
    shadowBlurs: PageTurnShadowBlurs(_style),
    completionAngle: completionAngle,
    fingerStart: fingerStart,
    fingerAcross: fingerAcross,
    leanAngle: leanAngle,
  );

  /// The slice that holds the flat point ([a], [s]).
  int _sliceOf(double a, double s) =>
      math.min(slices.n - 1, (slices.placeOf(a, s) * slices.n).floor());

  /// The flat point [a] across and [s] along the page: its slice, where the
  /// camera sees it on the canvas, its height, and whether its slice has
  /// turned more than half a turn.
  ({int slice, Offset seen, double z, bool turnedOver}) at(double a, double s) {
    final slice = _sliceOf(a, s);
    final point = slices.position(a, s);
    return (
      slice: slice,
      seen: seenOnCanvas(point, page, edge, mirrored: mirrored),
      z: point.$3,
      turnedOver: directions[slice] > math.pi,
    );
  }

  /// Each slice with width as it lies: where its first line's point lies,
  /// the ways along that line, square to it on the paper toward the slice,
  /// and square to the paper ([LeanSlices.sliceNormal]); and the line's point
  /// and direction on the flat page. Slices meet along their lines, so the
  /// line lies where either lays it.
  late final _planes = [
    for (var i = 0; i < slices.n; i++)
      if (slices.hasWidth(i))
        () {
          final (:pointA, :pointS, :dirA, :dirS) = slices.line(i);
          final at = slices.position(pointA, pointS);
          final along = _minus(
            slices.position(pointA + dirA, pointS + dirS),
            at,
          );
          final normal = slices.sliceNormal(i);
          return (
            slice: i,
            at: at,
            along: along,
            square: _cross(normal, along),
            normal: normal,
            flat: (pointA, pointS, dirA, dirS),
          );
        }(),
  ];

  /// The side of the paper the camera sees nearest it through the canvas
  /// point [seen], or null where it sees none of the page.
  ///
  /// The line of sight runs from the camera through where it sees [seen] at
  /// the stack's level, and meets each slice's plane once at most: there the
  /// paper is the slice's if its flat point lies on the page, in that slice,
  /// and is not hidden by the book, as the paper of a slice turned more than
  /// half a turn at or below the stack's top, seen within the original page,
  /// is. The camera sees the paper's front where the slice's normal points
  /// to its side of the slice.
  _Face? faceSeenAt(Offset seen) {
    final (canvasAlong, across) = edge.isVerticalAxis
        ? (seen.dy, seen.dx)
        : (seen.dx, seen.dy);
    final y =
        (edge.requiresCoordinateFlip ? length - canvasAlong : canvasAlong) /
        length;
    final x = mirrored ? width - across / length : across / length;
    final camera = (
      width / 2,
      PageTurnConstants.cameraAlong,
      PageTurnConstants.cameraDistance,
    );
    final sight = _minus((x, y, 0), camera);
    final withinPage = x >= 0 && x <= width && y >= 0 && y <= 1;
    _Face? face;
    var nearest = double.infinity;
    for (final (:slice, :at, :along, :square, :normal, :flat) in _planes) {
      // How far along the line of sight it meets the slice's plane.
      final f = _dot(normal, _minus(at, camera)) / _dot(normal, sight);
      if (!(f > 0 && f < nearest)) continue;
      final point = _plus(camera, sight, f);
      final (u, v) = (
        _dot(_minus(point, at), along),
        _dot(_minus(point, at), square),
      );
      final (pa, ps, da, ds) = flat;
      final (a, s) = (pa + u * da - v * ds, ps + u * ds + v * da);
      if (a < 0 || a > width || s < 0 || s > 1 || _sliceOf(a, s) != slice) {
        continue;
      }
      if (directions[slice] > math.pi && point.$3 <= 0 && withinPage) continue;
      nearest = f;
      face = _dot(normal, _minus(camera, point)) > 0 ? _Face.front : _Face.back;
    }
    return face;
  }
}

/// A side of the page.
enum _Face { front, back }

double _dot((double, double, double) p, (double, double, double) q) =>
    p.$1 * q.$1 + p.$2 * q.$2 + p.$3 * q.$3;

(double, double, double) _minus(
  (double, double, double) p,
  (double, double, double) q,
) => (p.$1 - q.$1, p.$2 - q.$2, p.$3 - q.$3);

/// [p] plus [f] times [q].
(double, double, double) _plus(
  (double, double, double) p,
  (double, double, double) q,
  double f,
) => (p.$1 + f * q.$1, p.$2 + f * q.$2, p.$3 + f * q.$3);

(double, double, double) _cross(
  (double, double, double) p,
  (double, double, double) q,
) => (
  p.$2 * q.$3 - p.$3 * q.$2,
  p.$3 * q.$1 - p.$1 * q.$3,
  p.$1 * q.$2 - p.$2 * q.$1,
);

/// The slices of a forward turn of a page [page] over its left edge in 100
/// strips, landing beside the stack (completionAngle 180), [progress] of the
/// way through: a turn that lands beside the stack stays in sight, so the side
/// view is [progress] through it too.
LeanSlices _besideTheStack(
  Size page, {
  required double leanAngle,
  required double fingerAcross,
  required double fingerStart,
  required double progress,
}) => LeanSlices(
  leanAngle: leanAngle,
  fingerAcross: fingerAcross,
  fingerStart: fingerStart,
  directions: PageTurnPainter.stripEnds(
    t: progress,
    curlIntensity: 1,
    completionAngle: 180,
    fingerStart: fingerStart,
    strips: 100,
  ).directions,
  width: page.height / page.width,
);

/// The side, in pixels, of [_whereImage].
const _whereSide = 256;

/// An image whose pixels hold where they are in it: red across, green down.
/// Laid over a page turning over its left edge, its red runs along the page
/// from the hinge and its green across it.
Future<ui.Image> _whereImage() {
  final pixels = Uint8List(4 * _whereSide * _whereSide);
  for (var k = 0; k < _whereSide * _whereSide; k++) {
    pixels
      ..[4 * k] = k % _whereSide
      ..[4 * k + 1] = k ~/ _whereSide
      ..[4 * k + 3] = 255;
  }
  return decodedImage(pixels, _whereSide, _whereSide);
}

/// How far, in [_whereImage]'s pixels, the place [colour] holds is from the
/// share [across] of the way across the page and [along] of the way along
/// it.
double _whereOff(Color colour, double across, double along) => math.sqrt(
  math.pow(colour.r * 255 + 0.5 - along * _whereSide, 2) +
      math.pow(colour.g * 255 + 0.5 - across * _whereSide, 2),
);
