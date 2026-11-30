import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';

import '../page_turn_inputs.dart';

/// How the reader's drag turns the pages of a [PageTurnView].
///
/// A drag goes forward, to the next page, or back, to the page before.
/// Forward is toward the side of the edge the pages turn over
/// ([PageTurnView.edge]). A drag goes back if the movement by which the view
/// claims it goes further back than across; any other drag goes forward.
///
/// A drag turns its page in one of two ways. Claimed on the page it turns,
/// it holds the paper under the finger there: the page turns so that paper
/// follows the finger, and leans toward a pull at a slant, as far as
/// [maxLeanAngle]. That is a drag forward on the page that turns to the next
/// and, in the book layout, a drag back on the page that faces it. Any other
/// drag turns its page through the drag box, from the page's free edge: a
/// drag back in the single layout, whose page comes from out of sight, and a
/// drag claimed off the page it turns. The box is [dragBoxFraction] of the
/// page's length, and the finger's way through it sets how far the page is
/// turned ([dragCurve]).
///
/// A page let go turns on or falls back: a flick ([flickSpeed]) decides by
/// its direction, and otherwise how far the drag has come does
/// ([dragProgressThreshold]).
///
/// A view checks these settings as it is built, and throws an
/// [ArgumentError] naming one that breaks its rule.
@immutable
class PageTurnDrag {
  /// Creates the settings of the reader's drag.
  const PageTurnDrag({
    this.dragCurve = Curves.linear,
    this.dragBoxFraction = 0.7,
    this.dragProgressThreshold = 0.3,
    this.flickSpeed = 0.1,
    this.nearEdgeMaxSpeedUp = 2,
    this.maxLeanAngle = PageTurnInputs.maxLeanAngle,
  });

  /// Maps how far the finger has come through the drag box to how far the
  /// page is turned, for a drag that turns the page through the box. The
  /// default turns the page in step with the finger; a curve such as
  /// [Curves.decelerate] turns it ahead. A drag that holds the paper takes no
  /// curve. Does not change when a page let go turns on.
  final Curve dragCurve;

  /// The share of the page's length that a drag through the drag box covers
  /// to turn the page all the way.
  ///
  /// Must be finite and greater than 0. Defaults to 0.7.
  final double dragBoxFraction;

  /// How far a page let go without a flick must have come to turn on: for a
  /// drag that holds the paper, this share of the pull that brings that paper
  /// to the hinge, and for a drag through the drag box, this share of the
  /// box. Short of that the page falls back.
  ///
  /// Must be greater than 0 and at most 1. Defaults to 0.3.
  final double dragProgressThreshold;

  /// The speed of a flick, in page lengths a second. A page let go faster than
  /// this along its length, having moved Flutter's least distance for a fling
  /// along it, is flicked: the way the drag turns it, it turns on however far
  /// it has come, and the other way it falls back.
  ///
  /// Must be finite and greater than 0. Defaults to 0.1.
  final double flickSpeed;

  /// How many times the finger's speed the paper moves at most, for a drag
  /// claimed nearer the hinge than the page turn can hold
  /// ([PageTurnInputs.maxFingerStart]). Such a drag holds the nearest paper
  /// the page turn can hold and moves it faster than the finger: as much
  /// faster as brings it to the hinge with the finger, but no more than this.
  ///
  /// Must be at least 1; [double.infinity] removes the limit. Defaults to 2.
  final double nearEdgeMaxSpeedUp;

  /// How far a page the drag holds leans toward a pull at a slant, at most:
  /// an angle in degrees from a pull straight toward the hinge, as
  /// [PageTurnAnimation.leanAngle] is. A pull at a steeper slant leans the
  /// page this far, and turns it by the part of the pull that goes that way.
  /// At 0 the page does not lean, and only the part of a pull that goes
  /// toward the hinge turns it.
  ///
  /// Must be from 0 to 90 ([PageTurnInputs.maxLeanAngle]). Defaults to 90, at
  /// which the page leans as far as any pull slants.
  final double maxLeanAngle;

  /// Creates a copy of these settings with the given ones replaced.
  PageTurnDrag copyWith({
    Curve? dragCurve,
    double? dragBoxFraction,
    double? dragProgressThreshold,
    double? flickSpeed,
    double? nearEdgeMaxSpeedUp,
    double? maxLeanAngle,
  }) {
    return PageTurnDrag(
      dragCurve: dragCurve ?? this.dragCurve,
      dragBoxFraction: dragBoxFraction ?? this.dragBoxFraction,
      dragProgressThreshold:
          dragProgressThreshold ?? this.dragProgressThreshold,
      flickSpeed: flickSpeed ?? this.flickSpeed,
      nearEdgeMaxSpeedUp: nearEdgeMaxSpeedUp ?? this.nearEdgeMaxSpeedUp,
      maxLeanAngle: maxLeanAngle ?? this.maxLeanAngle,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PageTurnDrag &&
        other.dragCurve == dragCurve &&
        other.dragBoxFraction == dragBoxFraction &&
        other.dragProgressThreshold == dragProgressThreshold &&
        other.flickSpeed == flickSpeed &&
        other.nearEdgeMaxSpeedUp == nearEdgeMaxSpeedUp &&
        other.maxLeanAngle == maxLeanAngle;
  }

  @override
  int get hashCode => Object.hash(
    dragCurve,
    dragBoxFraction,
    dragProgressThreshold,
    flickSpeed,
    nearEdgeMaxSpeedUp,
    maxLeanAngle,
  );

  @override
  String toString() {
    return 'PageTurnDrag('
        'dragCurve: $dragCurve, '
        'dragBoxFraction: $dragBoxFraction, '
        'dragProgressThreshold: $dragProgressThreshold, '
        'flickSpeed: $flickSpeed, '
        'nearEdgeMaxSpeedUp: $nearEdgeMaxSpeedUp, '
        'maxLeanAngle: $maxLeanAngle)';
  }
}

/// The check a view makes of its drag's settings.
extension PageTurnDragRules on PageTurnDrag {
  /// Throws an [ArgumentError] naming the first setting that breaks its rule,
  /// checked in this order: `dragBoxFraction`, `dragProgressThreshold`,
  /// `flickSpeed`, `nearEdgeMaxSpeedUp`, `maxLeanAngle`.
  void validate() {
    if (!(dragBoxFraction > 0 && dragBoxFraction.isFinite)) {
      throw ArgumentError.value(
        dragBoxFraction,
        'dragBoxFraction',
        'Must be finite and greater than 0.',
      );
    }
    if (!(dragProgressThreshold > 0 && dragProgressThreshold <= 1)) {
      throw ArgumentError.value(
        dragProgressThreshold,
        'dragProgressThreshold',
        'Must be greater than 0 and at most 1.',
      );
    }
    if (!(flickSpeed > 0 && flickSpeed.isFinite)) {
      throw ArgumentError.value(
        flickSpeed,
        'flickSpeed',
        'Must be finite and greater than 0.',
      );
    }
    if (!(nearEdgeMaxSpeedUp >= 1)) {
      throw ArgumentError.value(
        nearEdgeMaxSpeedUp,
        'nearEdgeMaxSpeedUp',
        'Must be at least 1.',
      );
    }
    if (!(maxLeanAngle >= 0 && maxLeanAngle <= PageTurnInputs.maxLeanAngle)) {
      throw ArgumentError.value(
        maxLeanAngle,
        'maxLeanAngle',
        'Must be from 0 to ${PageTurnInputs.maxLeanAngle}.',
      );
    }
  }
}
