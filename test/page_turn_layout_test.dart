import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:page_turn_animation/page_turn_animation.dart';
import 'package:page_turn_animation/src/view/page_turn_layout.dart';

void main() {
  const single = PageTurnLayout.single();
  const book = PageTurnLayout.book();
  const turnedOver = PageTurnLayout.book(backTurn: PageTurnBackTurn.turnedOver);

  test('layouts with the same settings are equal, and no others', () {
    // Built at run time, so that none is the same object as another.
    const single = PageTurnLayout.single;
    const book = PageTurnLayout.book;

    expect(single(), single());
    expect(single().hashCode, single().hashCode);
    expect(book(), book());
    expect(book().hashCode, book().hashCode);
    expect(book(cover: true), book(cover: true));
    expect(book(), isNot(book(cover: true)));
    expect(book(), isNot(book(backTurn: PageTurnBackTurn.turnedOver)));
    expect(single(), isNot(book()));
  });

  group('the sides shown', () {
    test('one sheet at a time, are the front of the sheet the position '
        'counts to', () {
      expect(
        [for (var p = 0; p < 3; p++) single.sidesAt(p)],
        [
          [0],
          [2],
          [4],
        ],
      );
      expect(single.lastPosition(3), 2);
    });

    test('in a book, are the back of the last sheet turned, then the front '
        'of the next', () {
      expect(
        [for (var p = 0; p < 4; p++) book.sidesAt(p)],
        [
          [-1, 0],
          [1, 2],
          [3, 4],
          [5, 6],
        ],
      );
      expect(book.lastPosition(3), 3);
    });

    test('each side is shown at one position, and a back in the single '
        'layout belongs to the position its sheet turns from', () {
      for (final layout in [single, book]) {
        for (var position = 0; position < 4; position++) {
          for (final side in layout.sidesAt(position)) {
            expect(layout.positionShowing(side), position);
          }
        }
      }
      expect(single.positionShowing(3), 1);
    });
  });

  test('a turn turns the front of the first sheet it turns and the back of '
      'the last, either way', () {
    for (final layout in [single, book]) {
      expect(layout.sidesTurned(0, 1), (0, 1));
      expect(layout.sidesTurned(1, 0), (0, 1));
      expect(layout.sidesTurned(1, 3), (2, 5));
      expect(layout.sidesTurned(3, 1), (2, 5));
    }
  });

  test('a turn shows the sides at both its positions and the sides it '
      'turns', () {
    // Sheets 1 and 2 turn: the front of sheet 1 and the back of sheet 2.
    expect(single.sidesOfTurn(1, 3), {2, 6, 5});
    expect(book.sidesOfTurn(3, 1), {5, 6, 1, 2});
  });

  group('where a side lies in a view of 800 by 600', () {
    const view = Size(800, 600);
    const whole = Rect.fromLTWH(0, 0, 800, 600);
    const left = Rect.fromLTWH(0, 0, 400, 600);
    const right = Rect.fromLTWH(400, 0, 400, 600);
    const top = Rect.fromLTWH(0, 0, 800, 300);
    const bottom = Rect.fromLTWH(0, 300, 800, 300);

    test('one sheet at a time, a side takes the whole view', () {
      for (final edge in PageTurnEdge.values) {
        expect(single.boxOf(2, edge).inView(view), whole);
        expect(single.boxOf(3, edge).inView(view), whole);
      }
    });

    // The half away from the edge and the half toward it.
    for (final (edge, away, toward) in [
      (PageTurnEdge.left, right, left),
      (PageTurnEdge.right, left, right),
      (PageTurnEdge.top, bottom, top),
      (PageTurnEdge.bottom, top, bottom),
    ]) {
      test('in a book whose sheets turn over the ${edge.name}, a front lies '
          'away from that edge and a back toward it', () {
        expect(book.boxOf(0, edge).inView(view), away);
        expect(book.boxOf(2, edge).inView(view), away);
        expect(book.boxOf(1, edge).inView(view), toward);
        expect(book.boxOf(3, edge).inView(view), toward);
      });
    }
  });

  group('the sheet a turn turns', () {
    PageTurnSheet sheet(
      PageTurnLayout layout, {
      required int from,
      required int to,
      PageTurnEdge edge = PageTurnEdge.left,
      bool dragged = false,
    }) => layout.sheetFor(from: from, to: to, edge: edge, dragged: dragged);

    test('one sheet at a time, is the sheets turned, front up, turned over '
        'the edge onto the back of the stack, or played backward', () {
      const forward = (
        face: 2,
        back: 3,
        edge: PageTurnEdge.left,
        direction: PageTurnDirection.forward,
        completionAngle: PageTurnInputs.standardCompletionAngle,
      );
      const backward = (
        face: 2,
        back: 3,
        edge: PageTurnEdge.left,
        direction: PageTurnDirection.backward,
        completionAngle: PageTurnInputs.standardCompletionAngle,
      );

      expect(sheet(single, from: 1, to: 2), forward);
      expect(sheet(single, from: 2, to: 1), backward);
      expect(sheet(single, from: 2, to: 1, dragged: true), backward);
      expect(sheet(single, from: 1, to: 4), (
        face: 2,
        back: 7,
        edge: PageTurnEdge.left,
        direction: PageTurnDirection.forward,
        completionAngle: PageTurnInputs.standardCompletionAngle,
      ));
    });

    test('in a book, turning on, is the sheets turned, front up, over the '
        'spine onto the facing side', () {
      const forward = (
        face: 2,
        back: 5,
        edge: PageTurnEdge.left,
        direction: PageTurnDirection.forward,
        completionAngle: PageTurnInputs.minCompletionAngle,
      );

      expect(sheet(book, from: 1, to: 3), forward);
      expect(sheet(book, from: 1, to: 3, dragged: true), forward);
    });

    test('in a book, turning back on its own, is the turn on played '
        'backward', () {
      expect(sheet(book, from: 3, to: 1), (
        face: 2,
        back: 5,
        edge: PageTurnEdge.left,
        direction: PageTurnDirection.backward,
        completionAngle: PageTurnInputs.minCompletionAngle,
      ));
    });

    for (final (edge, other) in [
      (PageTurnEdge.left, PageTurnEdge.right),
      (PageTurnEdge.right, PageTurnEdge.left),
      (PageTurnEdge.top, PageTurnEdge.bottom),
      (PageTurnEdge.bottom, PageTurnEdge.top),
    ]) {
      test('in a book whose sheets turn over the ${edge.name}, dragged back '
          'or turned over, is the sheets turned, back up, forward over the '
          '${other.name}', () {
        final turned = (
          face: 5,
          back: 2,
          edge: other,
          direction: PageTurnDirection.forward,
          completionAngle: PageTurnInputs.minCompletionAngle,
        );

        expect(sheet(book, from: 3, to: 1, edge: edge, dragged: true), turned);
        expect(sheet(turnedOver, from: 3, to: 1, edge: edge), turned);
      });
    }
  });

  test('names its layout and its settings', () {
    expect(const PageTurnLayout.single().toString(), 'PageTurnLayout.single()');
    expect(
      const PageTurnLayout.book(
        cover: true,
        backTurn: PageTurnBackTurn.turnedOver,
      ).toString(),
      'PageTurnLayout.book(cover: true, backTurn: turnedOver)',
    );
  });
}
