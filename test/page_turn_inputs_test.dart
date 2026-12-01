import 'package:flutter_test/flutter_test.dart';
import 'package:page_turn_animation/page_turn_animation.dart';

const _notFinite = [double.nan, double.infinity, double.negativeInfinity];

void main() {
  test('the standard turn is the greatest completion angle, 360, with the '
      'least finger start, 0', () {
    expect(PageTurnInputs.standardCompletionAngle, 360);
    expect(PageTurnInputs.minCompletionAngle, 180);
    expect(
      PageTurnInputs.maxCompletionAngle,
      PageTurnInputs.standardCompletionAngle,
    );
    expect(PageTurnInputs.standardFingerStart, 0);
    expect(PageTurnInputs.minFingerStart, PageTurnInputs.standardFingerStart);
    expect(PageTurnInputs.maxFingerStart, 0.9);
  });

  test('the standard finger across is the middle of the hinge, between 0 and '
      '1, and the standard lean angle is 0, straight toward the hinge, '
      'between -90 and 90', () {
    expect(PageTurnInputs.standardFingerAcross, 0.5);
    expect(PageTurnInputs.minFingerAcross, 0);
    expect(PageTurnInputs.maxFingerAcross, 1);
    expect(PageTurnInputs.standardLeanAngle, 0);
    expect(PageTurnInputs.minLeanAngle, -90);
    expect(PageTurnInputs.maxLeanAngle, 90);
  });

  test('accepts completion angles from 180 to 360 inclusive and no others', () {
    for (final angle in const [180.0, 180.5, 225.0, 270.0, 359.9, 360.0]) {
      expect(
        PageTurnInputs.isValidCompletionAngle(angle),
        isTrue,
        reason: '$angle',
      );
    }
    for (final angle in const [179.99, 360.01, 0.0, -360.0, ..._notFinite]) {
      expect(
        PageTurnInputs.isValidCompletionAngle(angle),
        isFalse,
        reason: '$angle',
      );
    }
  });

  test('accepts finger starts from 0 to 0.9 inclusive and no others', () {
    for (final fingerStart in const [0.0, -0.0, 0.001, 0.4, 0.9]) {
      expect(
        PageTurnInputs.isValidFingerStart(fingerStart),
        isTrue,
        reason: '$fingerStart',
      );
    }
    for (final fingerStart in const [
      -1e-9,
      -0.1,
      0.90001,
      1.0,
      ..._notFinite,
    ]) {
      expect(
        PageTurnInputs.isValidFingerStart(fingerStart),
        isFalse,
        reason: '$fingerStart',
      );
    }
  });

  test('accepts finger acrosses from 0 to 1 inclusive and no others', () {
    for (final fingerAcross in const [0.0, -0.0, 0.001, 0.5, 0.999, 1.0]) {
      expect(
        PageTurnInputs.isValidFingerAcross(fingerAcross),
        isTrue,
        reason: '$fingerAcross',
      );
    }
    for (final fingerAcross in const [
      -1e-9,
      -0.5,
      1.00001,
      2.0,
      ..._notFinite,
    ]) {
      expect(
        PageTurnInputs.isValidFingerAcross(fingerAcross),
        isFalse,
        reason: '$fingerAcross',
      );
    }
  });

  test('accepts lean angles from -90 to 90 inclusive and no others', () {
    for (final leanAngle in const [-90.0, -45.0, -0.0, 0.0, 30.0, 90.0]) {
      expect(
        PageTurnInputs.isValidLeanAngle(leanAngle),
        isTrue,
        reason: '$leanAngle',
      );
    }
    for (final leanAngle in const [-90.001, 90.001, 180.0, ..._notFinite]) {
      expect(
        PageTurnInputs.isValidLeanAngle(leanAngle),
        isFalse,
        reason: '$leanAngle',
      );
    }
  });

  test('validate passes accepted inputs, the bounds included, each given or '
      'left out', () {
    for (final (completionAngle, fingerStart, fingerAcross, leanAngle)
        in const [
          (
            PageTurnInputs.minCompletionAngle,
            PageTurnInputs.minFingerStart,
            PageTurnInputs.minFingerAcross,
            PageTurnInputs.minLeanAngle,
          ),
          (
            PageTurnInputs.maxCompletionAngle,
            PageTurnInputs.maxFingerStart,
            PageTurnInputs.maxFingerAcross,
            PageTurnInputs.maxLeanAngle,
          ),
        ]) {
      PageTurnInputs.validate(
        completionAngle: completionAngle,
        fingerStart: fingerStart,
        fingerAcross: fingerAcross,
        leanAngle: leanAngle,
      );
      PageTurnInputs.validate(
        completionAngle: completionAngle,
        fingerStart: fingerStart,
      );
      PageTurnInputs.validate(fingerAcross: fingerAcross, leanAngle: leanAngle);
    }
    PageTurnInputs.validate();
  });

  test('validate throws an ArgumentError naming the first input not '
      'accepted: the completion angle, the finger start, the finger across, '
      'then the lean angle', () {
    for (final (completionAngle, fingerStart, fingerAcross, leanAngle, name)
        in const [
          (179.0, 0.0, 0.5, 0.0, 'completionAngle'),
          (double.nan, 0.0, 0.5, 0.0, 'completionAngle'),
          (179.0, 1.0, 2.0, 100.0, 'completionAngle'),
          (360.0, 0.95, 0.5, 0.0, 'fingerStart'),
          (180.0, double.infinity, 0.5, 0.0, 'fingerStart'),
          (360.0, 0.95, -1.0, 100.0, 'fingerStart'),
          (360.0, 0.0, -0.01, 0.0, 'fingerAcross'),
          (360.0, 0.0, double.nan, 0.0, 'fingerAcross'),
          (360.0, 0.0, 1.5, -100.0, 'fingerAcross'),
          (360.0, 0.0, 0.5, 90.5, 'leanAngle'),
          (360.0, 0.0, 0.5, double.negativeInfinity, 'leanAngle'),
        ]) {
      expect(
        () => PageTurnInputs.validate(
          completionAngle: completionAngle,
          fingerStart: fingerStart,
          fingerAcross: fingerAcross,
          leanAngle: leanAngle,
        ),
        throwsA(isA<ArgumentError>().having((e) => e.name, 'name', name)),
        reason: '$completionAngle, $fingerStart, $fingerAcross, $leanAngle',
      );
    }
    expect(
      () => PageTurnInputs.validate(leanAngle: 100),
      throwsA(isA<ArgumentError>().having((e) => e.name, 'name', 'leanAngle')),
    );
  });
}
