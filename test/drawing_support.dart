import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:page_turn_animation/src/page_turn_constants.dart';
import 'package:page_turn_animation/page_turn_animation.dart';

/// The image [width] by [height] pixels of what [recorder] has recorded, its
/// picture disposed once the image is made.
Future<ui.Image> recordedImage(
  ui.PictureRecorder recorder,
  int width,
  int height,
) async {
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(width, height);
  } finally {
    picture.dispose();
  }
}

/// An image in one [colour].
Future<ui.Image> plainImage(Color colour) {
  final recorder = ui.PictureRecorder();
  Canvas(
    recorder,
  ).drawRect(const Rect.fromLTWH(0, 0, 100, 100), Paint()..color = colour);
  return recordedImage(recorder, 100, 100);
}

/// The image [width] by [height] pixels of RGBA [pixels].
Future<ui.Image> decodedImage(Uint8List pixels, int width, int height) {
  final completer = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    pixels,
    width,
    height,
    ui.PixelFormat.rgba8888,
    completer.complete,
  );
  return completer.future;
}

/// How much bigger than its size the painter's camera
/// ([PageTurnConstants.cameraDistance] page lengths up) sees a point at
/// height [z].
double seenScale(double z) =>
    PageTurnConstants.cameraDistance / (PageTurnConstants.cameraDistance - z);

/// Where the painter's camera, over [PageTurnConstants.cameraAlong] of the
/// page, sees a point [y] along the stack and [z] up, in page lengths along
/// the page from the hinge.
double seenAlong(double y, double z) =>
    PageTurnConstants.cameraAlong +
    (y - PageTurnConstants.cameraAlong) * seenScale(z);

/// Where the painter's camera sees the [point] (across, along and up, in page
/// lengths, as the painter's slices lay it) of a page [page] turning over
/// [edge], on the canvas, [mirrored] across the page's middle if so.
Offset seenOnCanvas(
  (double, double, double) point,
  Size page,
  PageTurnEdge edge, {
  bool mirrored = false,
}) {
  final (x, y, z) = point;
  final length = edge.isVerticalAxis ? page.height : page.width;
  final width = (edge.isVerticalAxis ? page.width : page.height) / length;
  final fromMiddle = (mirrored ? -1 : 1) * (x - width / 2);
  final along = seenAlong(y, z) * length;
  final across = (width / 2 + fromMiddle * seenScale(z)) * length;
  final canvasAlong = edge.requiresCoordinateFlip ? length - along : along;
  return edge.isVerticalAxis
      ? Offset(across, canvasAlong)
      : Offset(canvasAlong, across);
}

/// Mirrors [canvas], [width] by [height], across a page hinged at [edge]:
/// left to right for a top or bottom hinge, top to bottom for a left or right
/// one.
void mirror(Canvas canvas, double width, double height, PageTurnEdge edge) {
  final across = edge.isVerticalAxis;
  canvas
    ..translate(across ? width : 0, across ? 0 : height)
    ..scale(across ? -1 : 1, across ? 1 : -1);
}

/// What a painter draws on a page-sized canvas, with room for the page on
/// every side of its place: drawn in memory onto a canvas three pages wide
/// and high, transparent or [of]'s background, with the page's place in the
/// middle, and read back; nothing is saved.
class Drawn {
  Drawn._(this._pixels, this._page);

  /// Draws [painter] on a canvas of size [page] over [background] if given,
  /// mirrored across a page hinged at [mirroredOver] if given ([mirror]).
  static Future<Drawn> of(
    CustomPainter painter,
    Size page, {
    Color? background,
    PageTurnEdge? mirroredOver,
  }) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    if (background != null) {
      canvas.drawRect(Offset.zero & (page * 3), Paint()..color = background);
    }
    if (mirroredOver != null) {
      mirror(canvas, 3 * page.width, 3 * page.height, mirroredOver);
    }
    painter.paint(canvas..translate(page.width, page.height), page);
    final image = await recordedImage(
      recorder,
      3 * page.width.round(),
      3 * page.height.round(),
    );
    final pixels = (await image.toByteData())!;
    image.dispose();
    return Drawn._(pixels, page);
  }

  final ByteData _pixels;
  final Size _page;

  /// Whether [other] holds the same pixels.
  bool drawsAs(Drawn other) =>
      other._pixels.lengthInBytes == _pixels.lengthInBytes &&
      pixelsUnlike(other) == 0;

  /// How many of [other]'s pixels differ from these by more than [within]
  /// levels in a channel. [other] is drawn on a canvas of the same size.
  int pixelsUnlike(Drawn other, {int within = 0}) {
    var unlike = 0;
    for (var k = 0; k < _pixels.lengthInBytes; k += 4) {
      for (var channel = k; channel < k + 4; channel++) {
        final difference =
            other._pixels.getUint8(channel) - _pixels.getUint8(channel);
        if (difference.abs() > within) {
          unlike++;
          break;
        }
      }
    }
    return unlike;
  }

  /// The colour drawn at ([x], [y]) from the page's place's top left, or
  /// null where nothing is.
  Color? at(double x, double y) {
    final column = (x + _page.width).floor(), row = (y + _page.height).floor();
    final at = 4 * (row * 3 * _page.width.round() + column);
    if (_pixels.getUint8(at + 3) == 0) return null;
    return Color.fromARGB(
      _pixels.getUint8(at + 3),
      _pixels.getUint8(at),
      _pixels.getUint8(at + 1),
      _pixels.getUint8(at + 2),
    );
  }

  /// The least brightness drawn anywhere, of red, green and blue each 0 to
  /// 255.
  double get darkest {
    var darkest = 255.0;
    for (var k = 0; k < _pixels.lengthInBytes; k += 4) {
      darkest = math.min(
        darkest,
        (_pixels.getUint8(k) +
                _pixels.getUint8(k + 1) +
                _pixels.getUint8(k + 2)) /
            3,
      );
    }
    return darkest;
  }
}
