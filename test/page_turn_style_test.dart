import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:page_turn_animation/page_turn_animation.dart';
import 'package:page_turn_animation/src/page_turn_style.dart';

import 'colors.dart';
import 'drawing_support.dart';

/// A style with every field away from its default.
const _custom = PageTurnStyle(
  backgroundColor: Colors.grey,
  shadowColor: Colors.blue,
  shadowOpacity: 0.5,
  shadowBlurRadius: 15.5,
  shadowBeyondPage: true,
  lampDistanceFromPage: 3.5,
  segments: 50,
  curlIntensity: 1.5,
);

/// Each field: its name, how it is read, and a value other than
/// [_custom]'s.
final _fields = <(String, Object Function(PageTurnStyle), Object)>[
  ('backgroundColor', (s) => s.backgroundColor, Colors.red),
  ('shadowColor', (s) => s.shadowColor, Colors.green),
  ('shadowOpacity', (s) => s.shadowOpacity, 0.3),
  ('shadowBlurRadius', (s) => s.shadowBlurRadius, 30.0),
  ('shadowBeyondPage', (s) => s.shadowBeyondPage, false),
  ('lampDistanceFromPage', (s) => s.lampDistanceFromPage, 4.0),
  ('segments', (s) => s.segments, 200),
  ('curlIntensity', (s) => s.curlIntensity, 0.5),
];

/// An [ArgumentError] naming [setting].
Matcher _names(String setting) =>
    isArgumentError.having((error) => error.name, 'name', setting);

/// [_custom] with the field [name] changed to [value].
PageTurnStyle _changed(String name, Object value) => switch (name) {
  'backgroundColor' => _custom.copyWith(backgroundColor: value as Color),
  'shadowColor' => _custom.copyWith(shadowColor: value as Color),
  'shadowOpacity' => _custom.copyWith(shadowOpacity: value as double),
  'shadowBlurRadius' => _custom.copyWith(shadowBlurRadius: value as double),
  'shadowBeyondPage' => _custom.copyWith(shadowBeyondPage: value as bool),
  'lampDistanceFromPage' => _custom.copyWith(
    lampDistanceFromPage: value as double,
  ),
  'segments' => _custom.copyWith(segments: value as int),
  _ => _custom.copyWith(curlIntensity: value as double),
};

void main() {
  group('PageTurnStyle', () {
    group('constructor', () {
      test('creates instance with default values', () {
        const style = PageTurnStyle();

        expect(style.backgroundColor, Colors.white);
        expect(style.shadowColor, Colors.black);
        expect(style.shadowOpacity, 0.9);
        expect(style.shadowBlurRadius, 20.0);
        expect(style.shadowBeyondPage, isFalse);
        expect(style.lampDistanceFromPage, 2.0);
        expect(style.segments, 100);
        expect(style.curlIntensity, 1.0);
      });

      test('creates instance with custom values', () {
        expect(_custom.backgroundColor, Colors.grey);
        expect(_custom.shadowColor, Colors.blue);
        expect(_custom.shadowOpacity, 0.5);
        expect(_custom.shadowBlurRadius, 15.5);
        expect(_custom.shadowBeyondPage, isTrue);
        expect(_custom.lampDistanceFromPage, 3.5);
        expect(_custom.segments, 50);
        expect(_custom.curlIntensity, 1.5);
      });
    });

    group('validate', () {
      test('passes every setting at the bounds of its range', () {
        for (final style in const [
          PageTurnStyle(
            shadowOpacity: 0,
            shadowBlurRadius: 0,
            lampDistanceFromPage: 1.001,
            segments: 1,
            curlIntensity: 0.01,
          ),
          PageTurnStyle(shadowOpacity: 1),
          _custom,
        ]) {
          expect(style.validate, returnsNormally, reason: '$style');
        }
      });

      test('throws an ArgumentError naming a setting outside its range', () {
        for (final (setting, style) in const [
          ('shadowOpacity', PageTurnStyle(shadowOpacity: -0.1)),
          ('shadowOpacity', PageTurnStyle(shadowOpacity: 1.1)),
          ('shadowOpacity', PageTurnStyle(shadowOpacity: double.nan)),
          ('shadowBlurRadius', PageTurnStyle(shadowBlurRadius: -1)),
          (
            'shadowBlurRadius',
            PageTurnStyle(shadowBlurRadius: double.infinity),
          ),
          ('shadowBlurRadius', PageTurnStyle(shadowBlurRadius: double.nan)),
          ('lampDistanceFromPage', PageTurnStyle(lampDistanceFromPage: 1)),
          ('lampDistanceFromPage', PageTurnStyle(lampDistanceFromPage: -2)),
          (
            'lampDistanceFromPage',
            PageTurnStyle(lampDistanceFromPage: double.infinity),
          ),
          (
            'lampDistanceFromPage',
            PageTurnStyle(lampDistanceFromPage: double.nan),
          ),
          ('segments', PageTurnStyle(segments: 0)),
          ('segments', PageTurnStyle(segments: -1)),
          ('curlIntensity', PageTurnStyle(curlIntensity: 0)),
          ('curlIntensity', PageTurnStyle(curlIntensity: double.infinity)),
          ('curlIntensity', PageTurnStyle(curlIntensity: double.nan)),
        ]) {
          expect(style.validate, throwsA(_names(setting)), reason: '$style');
        }
      });

      test('names the first setting outside its range, in the order the '
          'settings are checked', () {
        const style = PageTurnStyle(
          shadowOpacity: 2,
          shadowBlurRadius: -1,
          lampDistanceFromPage: 0,
          segments: 0,
          curlIntensity: 0,
        );
        for (final (setting, broken) in [
          ('shadowOpacity', style),
          ('shadowBlurRadius', style.copyWith(shadowOpacity: 0.5)),
          (
            'lampDistanceFromPage',
            style.copyWith(shadowOpacity: 0.5, shadowBlurRadius: 1),
          ),
          (
            'segments',
            style.copyWith(
              shadowOpacity: 0.5,
              shadowBlurRadius: 1,
              lampDistanceFromPage: 2,
            ),
          ),
          (
            'curlIntensity',
            style.copyWith(
              shadowOpacity: 0.5,
              shadowBlurRadius: 1,
              lampDistanceFromPage: 2,
              segments: 10,
            ),
          ),
        ]) {
          expect(broken.validate, throwsA(_names(setting)), reason: setting);
        }
      });

      testWidgets('rejects a style where it draws a turn: in a '
          'PageTurnAnimation, a PageTurnView and a PageTurnDragProgress', (
        tester,
      ) async {
        final image = await tester.runAsync(() => plainImage(Colors.white));
        addTearDown(image!.dispose);

        for (final (setting, style) in const [
          (
            'shadowBlurRadius',
            PageTurnStyle(shadowBlurRadius: double.infinity),
          ),
          ('shadowBlurRadius', PageTurnStyle(shadowBlurRadius: double.nan)),
          // A shadow colour that cannot be drawn does not hide the setting.
          (
            'segments',
            PageTurnStyle(
              segments: 0,
              shadowColor: Color.from(
                alpha: 1,
                red: double.nan,
                green: 0,
                blue: 0,
              ),
            ),
          ),
        ]) {
          expect(
            () => PageTurnDragProgress(pageLength: 600, style: style),
            throwsA(_names(setting)),
            reason: '$style',
          );

          await tester.pumpWidget(
            PageTurnAnimation(
              image: image,
              animation: const AlwaysStoppedAnimation(0.5),
              direction: PageTurnDirection.forward,
              style: style,
            ),
          );
          expect(tester.takeException(), _names(setting), reason: '$style');

          await tester.pumpWidget(
            Directionality(
              textDirection: TextDirection.ltr,
              child: PageTurnView.builder(
                itemCount: 2,
                itemBuilder: (context, index) => const SizedBox.expand(),
                style: style,
              ),
            ),
          );
          expect(tester.takeException(), _names(setting), reason: '$style');
        }
      });
    });

    test('defaults equals default constructor', () {
      expect(PageTurnStyle.defaults, equals(const PageTurnStyle()));
    });

    group('copyWith', () {
      test('returns an equal copy when no parameters provided', () {
        expect(_custom.copyWith(), equals(_custom));
      });

      test('replaces the field given and keeps every other', () {
        for (final (name, _, value) in _fields) {
          final copy = _changed(name, value);
          for (final (other, read, _) in _fields) {
            expect(
              read(copy),
              other == name ? value : read(_custom),
              reason: '$name changed: $other',
            );
          }
        }
      });
    });

    group('equality', () {
      test('styles with the same fields are equal and hash alike', () {
        // Made as the program runs, so it is another object than [_custom].
        final same = PageTurnStyle.defaults.copyWith(
          backgroundColor: Colors.grey,
          shadowColor: Colors.blue,
          shadowOpacity: 0.5,
          shadowBlurRadius: 15.5,
          shadowBeyondPage: true,
          lampDistanceFromPage: 3.5,
          segments: 50,
          curlIntensity: 1.5,
        );

        expect(identical(same, _custom), isFalse);
        expect(same, equals(_custom));
        expect(same.hashCode, _custom.hashCode);
      });

      test('styles that differ in any one field are not equal, and hash '
          'differently', () {
        for (final (name, _, value) in _fields) {
          final changed = _changed(name, value);
          expect(changed, isNot(equals(_custom)), reason: name);
          expect(changed.hashCode, isNot(_custom.hashCode), reason: name);
        }
      });
    });

    test('toString names each field with its value', () {
      expect(
        _custom.toString(),
        'PageTurnStyle(backgroundColor: ${Colors.grey}, '
        'shadowColor: ${Colors.blue}, shadowOpacity: 0.5, '
        'shadowBlurRadius: 15.5, shadowBeyondPage: true, '
        'lampDistanceFromPage: 3.5, segments: 50, curlIntensity: 1.5)',
      );
    });
  });
}
