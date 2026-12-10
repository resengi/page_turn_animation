import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:page_turn_animation/page_turn_animation.dart';
import 'package:page_turn_animation/src/page_turn_lean.dart';
import 'package:page_turn_animation/src/page_turn_painter.dart';

import 'colors.dart';
import 'drawing_support.dart';

void main() {
  group('PageTurnPainter', () {
    late ui.Image testImage;

    setUpAll(() async {
      testImage = await plainImage(Colors.blue);
    });

    tearDownAll(() {
      testImage.dispose();
    });

    test('repaints when any one of its inputs changes, and not when none '
        'does', () async {
      final other = await plainImage(Colors.red);
      addTearDown(other.dispose);
      PageTurnPainter painter({
        ui.Image? image,
        double progress = 0.5,
        PageTurnDirection direction = PageTurnDirection.forward,
        PageTurnEdge edge = PageTurnEdge.top,
        PageTurnStyle style = const PageTurnStyle(),
        ui.Image? backImage,
        double completionAngle = PageTurnInputs.standardCompletionAngle,
        double fingerStart = PageTurnInputs.standardFingerStart,
        double fingerAcross = PageTurnInputs.standardFingerAcross,
        double leanAngle = PageTurnInputs.standardLeanAngle,
      }) => PageTurnPainter(
        image: image ?? testImage,
        progress: progress,
        direction: direction,
        edge: edge,
        style: style,
        shadowBlurs: PageTurnShadowBlurs(style),
        backImage: backImage,
        completionAngle: completionAngle,
        fingerStart: fingerStart,
        fingerAcross: fingerAcross,
        leanAngle: leanAngle,
      );

      final old = painter();
      expect(painter().shouldRepaint(old), isFalse);
      expect(
        painter(style: PageTurnStyle.defaults.copyWith()).shouldRepaint(old),
        isFalse,
      );
      for (final (input, changed) in [
        ('image', painter(image: other)),
        ('progress', painter(progress: 0.6)),
        ('direction', painter(direction: PageTurnDirection.backward)),
        ('edge', painter(edge: PageTurnEdge.bottom)),
        ('style', painter(style: const PageTurnStyle(shadowOpacity: 0.5))),
        ('backImage', painter(backImage: testImage)),
        ('completionAngle', painter(completionAngle: 225)),
        ('fingerStart', painter(fingerStart: 0.4)),
        ('fingerAcross', painter(fingerAcross: 0.2)),
        ('leanAngle', painter(leanAngle: 30)),
      ]) {
        expect(changed.shouldRepaint(old), isTrue, reason: input);
      }
    });

    test('frees the vertices and the shaders it draws with once it has '
        'drawn', () {
      final canvas = TestRecordingCanvas();
      PageTurnPainter(
        image: testImage,
        backImage: testImage,
        progress: 0.4,
        direction: PageTurnDirection.forward,
        edge: PageTurnEdge.left,
        style: const PageTurnStyle(),
        shadowBlurs: PageTurnShadowBlurs(const PageTurnStyle()),
        leanAngle: 30,
      ).paint(canvas, const Size(200, 300));

      final drawn = [
        for (final call in canvas.invocations)
          if (call.invocation.memberName == #drawVertices)
            call.invocation.positionalArguments,
      ];
      expect(drawn, isNotEmpty);
      for (final [vertices as ui.Vertices, _, paint as Paint] in drawn) {
        expect(vertices.debugDisposed, isTrue);
        expect(paint.shader!.debugDisposed, isTrue);
      }
    });

    test('draws nothing on a canvas without area', () {
      for (final size in const [
        Size.zero,
        Size(0, 300),
        Size(200, 0),
        Size(-100, -100),
      ]) {
        for (final edge in PageTurnEdge.values) {
          expect(
            (Canvas canvas) => PageTurnPainter(
              image: testImage,
              progress: 0.5,
              direction: PageTurnDirection.forward,
              edge: edge,
              style: const PageTurnStyle(),
              shadowBlurs: PageTurnShadowBlurs(const PageTurnStyle()),
            ).paint(canvas, size),
            paintsNothing,
            reason: '$size ${edge.name}',
          );
        }
      }
    });

    test('draws a progress below 0 as 0, and one above 1 or not a number as '
        '1', () async {
      // A leaned turn that lands beside the stack, so the page is in sight
      // at both ends.
      const page = Size(200, 300);
      Future<Drawn> drawn(double progress) => Drawn.of(
        PageTurnPainter(
          image: testImage,
          progress: progress,
          direction: PageTurnDirection.forward,
          edge: PageTurnEdge.left,
          style: const PageTurnStyle(),
          shadowBlurs: PageTurnShadowBlurs(const PageTurnStyle()),
          completionAngle: 180,
          leanAngle: 30,
        ),
        page,
      );
      for (final (outside, end) in const [
        (-0.5, 0.0),
        (-1e9, 0.0),
        (1.5, 1.0),
        (double.infinity, 1.0),
        (double.nan, 1.0),
      ]) {
        expect(
          (await drawn(outside)).drawsAs(await drawn(end)),
          isTrue,
          reason: '$outside',
        );
      }
    });

    test('cuts the page into no more strips than it has logical pixels of '
        'length', () async {
      // Hinged at the top, the page is 300 logical pixels long.
      const page = Size(200, 300);
      Future<Drawn> drawn(int segments) {
        final style = PageTurnStyle(segments: segments);
        return Drawn.of(
          PageTurnPainter(
            image: testImage,
            progress: 0.4,
            direction: PageTurnDirection.forward,
            edge: PageTurnEdge.top,
            style: style,
            shadowBlurs: PageTurnShadowBlurs(style),
          ),
          page,
        );
      }

      final inPixels = await drawn(300);
      expect((await drawn(500)).drawsAs(inPixels), isTrue);
      expect((await drawn(299)).drawsAs(inPixels), isFalse);
    });

    group('hidden paper', () {
      const page = Size(300, 200);
      const reverse = Colors.white;

      /// A forward turn at [progress] over a left hinge, with [curlIntensity]
      /// and [completionAngle], in 150 strips and without shading.
      PageTurnPainter painter(
        double progress, {
        double curlIntensity = 1,
        double completionAngle = PageTurnInputs.standardCompletionAngle,
      }) {
        final style = PageTurnStyle(
          shadowOpacity: 0,
          segments: 150,
          curlIntensity: curlIntensity,
        );
        return PageTurnPainter(
          image: testImage,
          progress: progress,
          direction: PageTurnDirection.forward,
          edge: PageTurnEdge.left,
          style: style,
          shadowBlurs: PageTurnShadowBlurs(style),
          completionAngle: completionAngle,
        );
      }

      /// Across the middle of the page, from the hinge's far side to the free
      /// edge: each logical pixel's colour where it is drawn, or null.
      Future<List<Color?>> middleRow(PageTurnPainter painter) async {
        final drawn = await Drawn.of(painter, page);
        return [
          for (var x = -page.width; x < page.width; x++)
            drawn.at(x + 0.5, page.height / 2),
        ];
      }

      test('at the start of the turn, the page lies flat over itself, '
          'showing its front', () async {
        final drawn = await Drawn.of(painter(0), page);
        for (var x = -page.width; x < 2 * page.width; x += 5) {
          for (var y = -page.height; y < 2 * page.height; y += 5) {
            final onPage =
                x >= 0 && x < page.width && y >= 0 && y < page.height;
            expect(
              drawn.at(x + 0.5, y + 0.5),
              onPage ? isSameColorAs(Colors.blue) : isNull,
              reason: '($x, $y)',
            );
          }
        }
      });

      test('at the end of the turn nothing is drawn, at any curl '
          'intensity', () {
        // The turn ends where the last of the page goes out of sight behind
        // the stack, so none of it is drawn.
        for (final curlIntensity in const [0.25, 1.0, 4.0]) {
          final canvas = TestRecordingCanvas();
          painter(1, curlIntensity: curlIntensity).paint(canvas, page);
          expect(canvas.invocations, isEmpty, reason: 'curl $curlIntensity');
        }
      });

      test('at the end of a 180° turn the page lies flat beside the stack, '
          'showing its reverse, at any curl intensity', () async {
        for (final curlIntensity in const [0.25, 1.0, 4.0]) {
          final drawn = await Drawn.of(
            painter(1, curlIntensity: curlIntensity, completionAngle: 180),
            page,
          );
          for (var x = -page.width; x < page.width; x += 5) {
            for (var y = 0.0; y < page.height; y += 5) {
              expect(
                drawn.at(x + 0.5, y + 0.5),
                x < 0 ? reverse : null,
                reason: 'curl $curlIntensity ($x, $y)',
              );
            }
          }
        }
      });

      test('on a straight turn the page is drawn where the side view\'s strips '
          'are seen: across its middle, from the nearest strip end to the '
          'furthest', () async {
        for (final progress in const [0.1, 0.25, 0.4]) {
          final row = await middleRow(painter(progress));
          final drawn = [
            for (var x = 0; x < row.length; x++)
              if (row[x] != null) x - page.width,
          ];
          final seen = [
            for (var k = 0; k <= 150; k++)
              PageTurnPainter.paperAlong(
                    progress: progress,
                    paperPosition: k / 150,
                    pageLength: page.width,
                    style: const PageTurnStyle(shadowOpacity: 0, segments: 150),
                    completionAngle: PageTurnInputs.standardCompletionAngle,
                    fingerStart: PageTurnInputs.standardFingerStart,
                  ) *
                  page.width,
          ];
          expect(
            drawn.first,
            closeTo(seen.reduce(math.min), 1),
            reason: '$progress',
          );
          expect(
            drawn.last + 1,
            closeTo(seen.reduce(math.max), 1),
            reason: '$progress',
          );
        }
      });

      test('a straight turn whose free edge would go into the book draws it '
          'on the stack\'s top', () async {
        // In two strips with a slight curl, held 0.15 in from the free edge,
        // a tenth of the way through the turn the side view carries the free
        // edge below the stack's top.
        const style = PageTurnStyle(
          shadowOpacity: 0,
          segments: 2,
          curlIntensity: 0.25,
        );
        const fingerStart = 0.15, progress = 0.1;
        final (:y, :z, :directions) = PageTurnPainter.stripEnds(
          t: progress,
          curlIntensity: 0.25,
          completionAngle: 180,
          fingerStart: fingerStart,
          strips: 2,
        );
        expect(z[2], lessThan(-0.05));
        final (_, freeEdge, onTop) = LeanSlices(
          leanAngle: 0,
          fingerAcross: 0.5,
          fingerStart: fingerStart,
          directions: directions,
          width: page.height / page.width,
        ).turnedUpOnLine(2, (0, y[2], z[2]))!;
        expect(onTop, 0);
        final row = await middleRow(
          PageTurnPainter(
            image: testImage,
            progress: progress,
            direction: PageTurnDirection.forward,
            edge: PageTurnEdge.left,
            style: style,
            shadowBlurs: PageTurnShadowBlurs(style),
            completionAngle: 180,
            fingerStart: fingerStart,
          ),
        );
        final drawn = [
          for (var x = 0; x < row.length; x++)
            if (row[x] != null) x - page.width,
        ];
        // On the stack's top the camera sees the paper where it lies.
        expect(drawn.last + 1, closeTo(freeEdge * page.width, 1));
      });

      test('what is drawn of the page changes smoothly through the turn, at '
          'any curl intensity', () async {
        // From one step of progress to the next (0.002), how much of the
        // page's length is drawn across its middle changes by less than 6 of
        // its 300 logical pixels: no more paper than that is hidden or shown
        // all at once.
        for (final curlIntensity in const [0.25, 1.0, 4.0]) {
          int drawnLength(List<Color?> row) =>
              row.where((colour) => colour != null).length;
          var previous = drawnLength(
            await middleRow(painter(0, curlIntensity: curlIntensity)),
          );
          for (var i = 1; i <= 500; i++) {
            final progress = i / 500;
            final current = drawnLength(
              await middleRow(painter(progress, curlIntensity: curlIntensity)),
            );
            expect(
              (current - previous).abs(),
              lessThan(6),
              reason: 'curl $curlIntensity progress $progress',
            );
            previous = current;
          }
        }
      });

      test('as the page comes down the back of the stack, only its rounded '
          'top over the hinge is seen, showing its reverse', () async {
        // The page has rolled over the hinge: its top, beyond the hinge, shows
        // the page's plain reverse, and the rest hangs down the back of the
        // stack under the original page, where none of it is drawn.
        for (final progress in const [0.65, 0.75, 0.8]) {
          final row = await middleRow(painter(progress));
          expect(row.whereType<Color>(), isNotEmpty, reason: '$progress');
          for (var x = 0; x < row.length; x++) {
            if (row[x] == null) continue;
            final reason = 'progress $progress at ${x - page.width}';
            expect(x, lessThan(page.width), reason: reason);
            expect(row[x], reverse, reason: reason);
          }
        }
      });
    });

    test('a page pulled along the hinge and held at its end paints without '
        'failing, in any number of strips', () {
      // Held at the hinge's end and pulled straight along it, the held spot's
      // line runs along the page's side: the paper past it has no width.
      for (final (leanAngle, fingerAcross) in const [
        (90.0, 0.0),
        (-90.0, 1.0),
      ]) {
        for (final (edge, size) in const [
          (PageTurnEdge.right, Size(317, 377)),
          (PageTurnEdge.top, Size(400, 800)),
          (PageTurnEdge.top, Size(390, 844)),
        ]) {
          for (final segments in [1, 2, 4, 10, 100]) {
            for (final fingerStart in [0.3, 0.5, 0.8]) {
              for (final progress in [0.02, 0.3, 0.6]) {
                final recorder = ui.PictureRecorder();
                final style = PageTurnStyle(segments: segments);
                expect(
                  () => PageTurnPainter(
                    image: testImage,
                    progress: progress,
                    direction: PageTurnDirection.forward,
                    edge: edge,
                    style: style,
                    shadowBlurs: PageTurnShadowBlurs(style),
                    fingerStart: fingerStart,
                    fingerAcross: fingerAcross,
                    leanAngle: leanAngle,
                  ).paint(Canvas(recorder), size),
                  returnsNormally,
                  reason:
                      'lean $leanAngle, $size, $segments segments, start '
                      '$fingerStart at $progress',
                );
                recorder.endRecording().dispose();
              }
            }
          }
        }
      }
    });

    test('paints a page with more vertices than one draw takes', () {
      // A page 40 page lengths along the hinge, leaned, in 200 strips: a
      // side's run of slices has more vertices than one draw's 16-bit
      // indices reach, and so has its shadow on the stack, so each is drawn
      // in several draws, each index checked to fit.
      final recorder = ui.PictureRecorder();
      expect(() {
        const style = PageTurnStyle(segments: 200);
        return PageTurnPainter(
          image: testImage,
          backImage: testImage,
          progress: 0.2,
          direction: PageTurnDirection.forward,
          edge: PageTurnEdge.left,
          style: style,
          shadowBlurs: PageTurnShadowBlurs(style),
          completionAngle: 360,
          fingerStart: 0.3,
          fingerAcross: 0.8,
          leanAngle: 30,
        ).paint(Canvas(recorder), const Size(200, 8000));
      }, returnsNormally);
      recorder.endRecording().dispose();
    });

    test('a page leaned toward the hinge\'s start draws as the page leaned as '
        'far toward its far end, held as far from it, mirrored', () async {
      // The pull toward the far end, drawn from the mirrored image on a
      // mirrored canvas, is the same to within rounding: a level of a
      // channel, apart from a few pixels along the page's edges, which a
      // renderer need not smooth alike mirrored (a browser's differ in at
      // most 15 of these 316,800; a page drawn the wrong way round differs
      // in thousands). The image has a red corner, so it reads only one way.
      const page = Size(160, 220);
      final recorder = ui.PictureRecorder();
      Canvas(recorder)
        ..drawColor(Colors.blue, BlendMode.src)
        ..drawRect(
          const Rect.fromLTWH(0, 0, 30, 60),
          Paint()..color = Colors.red,
        );
      final image = await recordedImage(recorder, 100, 100);
      addTearDown(image.dispose);
      for (final edge in PageTurnEdge.values) {
        final mirroredImage = await _mirrored(image, edge);
        for (final (leanAngle, fingerAcross, progress) in const [
          (40.0, 0.3, 0.3),
          (75.0, 0.8, 0.5),
          (90.0, 1.0, 0.4),
        ]) {
          PageTurnPainter painter(ui.Image image, double lean, double across) =>
              PageTurnPainter(
                image: image,
                backImage: image,
                progress: progress,
                direction: PageTurnDirection.forward,
                edge: edge,
                style: const PageTurnStyle(),
                shadowBlurs: PageTurnShadowBlurs(const PageTurnStyle()),
                completionAngle: 300,
                fingerStart: 0.3,
                fingerAcross: across,
                leanAngle: lean,
              );
          final start = await Drawn.of(
            painter(image, -leanAngle, fingerAcross),
            page,
          );
          final far = await Drawn.of(
            painter(mirroredImage, leanAngle, 1 - fingerAcross),
            page,
            mirroredOver: edge,
          );
          expect(
            start.pixelsUnlike(far, within: 1),
            lessThanOrEqualTo(32),
            reason: '${edge.name}, lean $leanAngle',
          );
        }
        mirroredImage.dispose();
      }
    });

    test('a page leaned less than the least lean angle either way, at the '
        'smallest angles too, paints as the straight page', () async {
      const page = Size(317, 377);
      for (final segments in [1, 2, 3, 5, 100]) {
        for (final progress in [0.2, 0.5, 0.9]) {
          Future<Drawn> drawn(double leanAngle) {
            final style = PageTurnStyle(segments: segments);
            return Drawn.of(
              PageTurnPainter(
                image: testImage,
                progress: progress,
                direction: PageTurnDirection.forward,
                edge: PageTurnEdge.left,
                style: style,
                shadowBlurs: PageTurnShadowBlurs(style),
                completionAngle: 300,
                fingerStart: 0.3,
                fingerAcross: 0.2,
                leanAngle: leanAngle,
              ),
              page,
            );
          }

          final straight = await drawn(0);
          for (final leanAngle in [
            double.minPositive,
            -double.minPositive,
            1e-300,
            1e-15,
            -1e-4 / 2,
          ]) {
            expect(
              (await drawn(leanAngle)).drawsAs(straight),
              isTrue,
              reason: 'lean $leanAngle, $segments segments at $progress',
            );
          }
        }
      }
    });

    test('shades the back without a back image as it shades a back image '
        'in the background colour, within a level', () async {
      // Shading laid over the plain colour as each point is worked out, or
      // over the image as each pixel is drawn, differs only in rounding.
      const page = Size(300, 400);
      final front = await plainImage(const Color(0xFF3366AA));
      addTearDown(front.dispose);
      for (final background in const [
        Color(0xFFFFFFFF),
        Color(0xFFF4F1EA),
        Color(0xFF203040),
      ]) {
        final back = await plainImage(background);
        addTearDown(back.dispose);
        for (final (angle, leanAngle, progress, fingerAcross) in const [
          (180.0, 0.0, 0.6, 0.5),
          (180.0, 25.0, 0.7, 0.7),
          (300.0, -40.0, 0.8, 0.3),
        ]) {
          PageTurnPainter painter(ui.Image? backImage) {
            final style = PageTurnStyle(backgroundColor: background);
            return PageTurnPainter(
              image: front,
              backImage: backImage,
              progress: progress,
              direction: PageTurnDirection.forward,
              edge: PageTurnEdge.left,
              style: style,
              shadowBlurs: PageTurnShadowBlurs(style),
              completionAngle: angle,
              fingerStart: 0.3,
              fingerAcross: fingerAcross,
              leanAngle: leanAngle,
            );
          }

          final withImage = await Drawn.of(painter(back), page);
          final plain = await Drawn.of(painter(null), page);
          expect(
            plain.pixelsUnlike(withImage, within: 1),
            0,
            reason: '$background, turned $angle°, lean $leanAngle',
          );
        }
      }
    });

    test('shading a translucent plain reverse preserves its opacity like '
        'an image of the same colour', () async {
      const page = Size(300, 200);
      final front = await plainImage(Colors.white);
      addTearDown(front.dispose);
      for (final colour in const [Color(0x80406080), Color(0x00000000)]) {
        final back = await plainImage(colour);
        addTearDown(back.dispose);
        PageTurnPainter painter(ui.Image? backImage) {
          final style = PageTurnStyle(
            backgroundColor: colour,
            shadowBlurRadius: 0,
          );
          return PageTurnPainter(
            image: front,
            backImage: backImage,
            progress: 0.62,
            direction: PageTurnDirection.forward,
            edge: PageTurnEdge.left,
            completionAngle: 180,
            style: style,
            shadowBlurs: PageTurnShadowBlurs(style),
          );
        }

        final plain = await Drawn.of(painter(null), page);
        final explicit = await Drawn.of(painter(back), page);
        expect(plain.pixelsUnlike(explicit, within: 2), 0, reason: '$colour');
      }
    });

    group('back of the page', () {
      const page = Size(300, 200);
      // The front and back images, neither square nor the same size, each in
      // four colours, a quarter each from its top left: so where each is laid,
      // and which way round, shows.
      const frontQuarters = [
        Colors.red,
        Colors.green,
        Colors.blue,
        Colors.cyan,
      ];
      const backQuarters = [
        Colors.orange,
        Colors.purple,
        Colors.yellow,
        Colors.pink,
      ];
      late ui.Image frontImage, backImage;

      setUpAll(() async {
        frontImage = await _quartered(80, 50, frontQuarters);
        backImage = await _quartered(60, 90, backQuarters);
      });

      tearDownAll(() {
        frontImage.dispose();
        backImage.dispose();
      });

      /// A turn with [backImage] or without one, without shading.
      PageTurnPainter painter({
        required PageTurnEdge edge,
        required double progress,
        PageTurnDirection direction = PageTurnDirection.forward,
        double completionAngle = PageTurnInputs.standardCompletionAngle,
        ui.Image? backImage,
      }) {
        const style = PageTurnStyle(shadowOpacity: 0, segments: 150);
        return PageTurnPainter(
          image: frontImage,
          backImage: backImage,
          progress: progress,
          direction: direction,
          edge: edge,
          style: style,
          shadowBlurs: PageTurnShadowBlurs(style),
          completionAngle: completionAngle,
        );
      }

      /// Expects [drawn] to show an image in four [quarters] laid flat over
      /// the page-sized place from ([left], [top]), the right way round: each
      /// quarter of the place shows that quarter of the image.
      void expectLaidFlat(
        Drawn drawn,
        List<Color> quarters, {
        required double left,
        required double top,
        required String reason,
      }) {
        for (final (k, x, y) in const [
          (0, 0.25, 0.25),
          (1, 0.75, 0.25),
          (2, 0.25, 0.75),
          (3, 0.75, 0.75),
        ]) {
          expect(
            drawn.at(left + x * page.width, top + y * page.height),
            isSameColorAs(quarters[k]),
            reason: '$reason, quarter $k',
          );
        }
      }

      test('wherever the page shows its plain reverse without a back image, '
          'it shows the back image with one, and everything else is drawn '
          'the same', () async {
        for (final edge in PageTurnEdge.values) {
          for (final completionAngle in const [360.0, 180.0]) {
            for (final progress in const [0.3, 0.5, 0.75]) {
              final reason =
                  '${edge.name} angle $completionAngle progress $progress';
              final plain = await Drawn.of(
                painter(
                  edge: edge,
                  progress: progress,
                  completionAngle: completionAngle,
                ),
                page,
              );
              final backed = await Drawn.of(
                painter(
                  edge: edge,
                  progress: progress,
                  completionAngle: completionAngle,
                  backImage: backImage,
                ),
                page,
              );
              var backs = 0;
              for (var x = -page.width; x < 2 * page.width; x += 3) {
                for (var y = -page.height; y < 2 * page.height; y += 3) {
                  final was = plain.at(x + 0.5, y + 0.5);
                  final now = backed.at(x + 0.5, y + 0.5);
                  if (was == Colors.white) {
                    // The back image's colours, or between two of them where
                    // its quarters meet.
                    expect(
                      now,
                      isNot(Colors.white),
                      reason: '$reason ($x, $y)',
                    );
                    expect(now, isNotNull, reason: '$reason ($x, $y)');
                    backs++;
                  } else {
                    expect(now, was, reason: '$reason ($x, $y)');
                  }
                }
              }
              expect(backs, greaterThan(0), reason: reason);
            }
          }
        }
      });

      test(
        'at the start of the turn, the front image lies over the stack '
        'the right way round, on every edge and in either direction',
        () async {
          // A backward turn ends where a forward turn starts.
          const starts = [
            (PageTurnDirection.forward, 0.0),
            (PageTurnDirection.backward, 1.0),
          ];
          for (final edge in PageTurnEdge.values) {
            for (final (direction, progress) in starts) {
              expectLaidFlat(
                await Drawn.of(
                  painter(
                    edge: edge,
                    progress: progress,
                    direction: direction,
                    backImage: backImage,
                  ),
                  page,
                ),
                frontQuarters,
                left: 0,
                top: 0,
                reason: '${edge.name} ${direction.name}',
              );
            }
          }
        },
      );

      test(
        'at the end of a 180° turn, the back image lies beside the stack '
        'the right way round, on every edge and in either direction',
        () async {
          // A backward turn starts where a forward turn ends.
          const ends = [
            (PageTurnDirection.forward, 1.0),
            (PageTurnDirection.backward, 0.0),
          ];
          for (final edge in PageTurnEdge.values) {
            // Beside the stack, past the hinge.
            final (left, top) = switch (edge) {
              PageTurnEdge.left => (-page.width, 0.0),
              PageTurnEdge.right => (page.width, 0.0),
              PageTurnEdge.top => (0.0, -page.height),
              PageTurnEdge.bottom => (0.0, page.height),
            };
            for (final (direction, progress) in ends) {
              expectLaidFlat(
                await Drawn.of(
                  painter(
                    edge: edge,
                    progress: progress,
                    direction: direction,
                    completionAngle: 180,
                    backImage: backImage,
                  ),
                  page,
                ),
                backQuarters,
                left: left,
                top: top,
                reason: '${edge.name} ${direction.name}',
              );
            }
          }
        },
      );

      test(
        'at the end of a 180° turn, without a back image, the plain reverse '
        'lies beside the stack in the front image\'s outline: see-through '
        'where the front is, on every edge and in either direction',
        () async {
          // The front's top right quarter is see-through. Turned over the
          // hinge it lies across the hinge from where it was: at the top
          // left over a left or right hinge, at the bottom right over a top
          // or bottom one.
          final front = await _quartered(80, 50, const [
            Colors.red,
            Color(0x00000000),
            Colors.blue,
            Colors.cyan,
          ]);
          addTearDown(front.dispose);
          const ends = [
            (PageTurnDirection.forward, 1.0),
            (PageTurnDirection.backward, 0.0),
          ];
          for (final edge in PageTurnEdge.values) {
            // Beside the stack, past the hinge.
            final (left, top, seeThrough) = switch (edge) {
              PageTurnEdge.left => (-page.width, 0.0, 0),
              PageTurnEdge.right => (page.width, 0.0, 0),
              PageTurnEdge.top => (0.0, -page.height, 3),
              PageTurnEdge.bottom => (0.0, page.height, 3),
            };
            for (final (direction, progress) in ends) {
              const style = PageTurnStyle(
                shadowOpacity: 0,
                segments: 150,
                backgroundColor: Colors.amber,
              );
              final drawn = await Drawn.of(
                PageTurnPainter(
                  image: front,
                  progress: progress,
                  direction: direction,
                  edge: edge,
                  style: style,
                  shadowBlurs: PageTurnShadowBlurs(style),
                  completionAngle: 180,
                ),
                page,
              );
              for (final (k, x, y) in const [
                (0, 0.25, 0.25),
                (1, 0.75, 0.25),
                (2, 0.25, 0.75),
                (3, 0.75, 0.75),
              ]) {
                expect(
                  drawn.at(left + x * page.width, top + y * page.height),
                  k == seeThrough ? isNull : isSameColorAs(Colors.amber),
                  reason: '${edge.name} ${direction.name}, quarter $k',
                );
              }
            }
          }
        },
      );
    });
  });

  group('StaticImagePainter', () {
    const quarters = [Colors.red, Colors.green, Colors.blue, Colors.cyan];
    late ui.Image image;

    setUpAll(() async {
      image = await _quartered(40, 30, quarters);
    });

    tearDownAll(() {
      image.dispose();
    });

    test('repaints for another image, and not for the same one', () async {
      final other = await plainImage(Colors.red);
      addTearDown(other.dispose);
      final painter = StaticImagePainter(image: image);

      expect(StaticImagePainter(image: image).shouldRepaint(painter), isFalse);
      expect(StaticImagePainter(image: other).shouldRepaint(painter), isTrue);
    });

    test('paints nothing on a canvas without area', () {
      for (final size in const [Size.zero, Size(0, 300), Size(-100, -100)]) {
        expect(
          (Canvas canvas) =>
              StaticImagePainter(image: image).paint(canvas, size),
          paintsNothing,
          reason: '$size',
        );
      }
    });

    test('stretches the image over the whole canvas, at any aspect '
        'ratio', () async {
      for (final size in const [
        Size(200, 300),
        Size(500, 100),
        Size(100, 500),
      ]) {
        final drawn = await Drawn.of(StaticImagePainter(image: image), size);
        for (final (k, x, y) in const [
          (0, 0.25, 0.25),
          (1, 0.75, 0.25),
          (2, 0.25, 0.75),
          (3, 0.75, 0.75),
        ]) {
          expect(
            drawn.at(x * size.width, y * size.height),
            isSameColorAs(quarters[k]),
            reason: '$size, quarter $k',
          );
        }
        for (final (x, y) in [
          (-1.0, size.height / 2),
          (size.width + 1, size.height / 2),
          (size.width / 2, -1.0),
          (size.width / 2, size.height + 1),
        ]) {
          expect(drawn.at(x, y), isNull, reason: '$size, ($x, $y)');
        }
      }
    });
  });
}

/// An image [width] by [height] pixels in four colours, a quarter each:
/// [quarters] from its top left, then top right, bottom left and bottom right.
Future<ui.Image> _quartered(int width, int height, List<Color> quarters) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final w = width / 2, h = height / 2;
  for (final (k, colour) in quarters.indexed) {
    canvas.drawRect(
      Rect.fromLTWH(k.isEven ? 0 : w, k < 2 ? 0 : h, w, h),
      Paint()..color = colour,
    );
  }
  return recordedImage(recorder, width, height);
}

/// [image] mirrored across a page hinged at [edge] ([mirror]).
Future<ui.Image> _mirrored(ui.Image image, PageTurnEdge edge) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  mirror(canvas, image.width.toDouble(), image.height.toDouble(), edge);
  canvas.drawImage(image, Offset.zero, Paint());
  return recordedImage(recorder, image.width, image.height);
}
