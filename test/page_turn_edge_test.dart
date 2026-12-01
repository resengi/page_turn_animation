import 'package:flutter_test/flutter_test.dart';
import 'package:page_turn_animation/page_turn_animation.dart';

void main() {
  test('the page\'s length runs down the screen for a top or bottom hinge, '
      'and from the far side for a bottom or right one', () {
    for (final (edge, vertical, flipped) in const [
      (PageTurnEdge.top, true, false),
      (PageTurnEdge.bottom, true, true),
      (PageTurnEdge.left, false, false),
      (PageTurnEdge.right, false, true),
    ]) {
      expect(edge.isVerticalAxis, vertical, reason: edge.name);
      expect(edge.requiresCoordinateFlip, flipped, reason: edge.name);
    }
  });

  test('a move is taken apart into how far it goes toward the hinge and how '
      'far along the hinge toward its far end', () {
    // Right 3 and down 5.
    const moved = Offset(3, 5);
    for (final (edge, toward, alongHinge) in const [
      (PageTurnEdge.top, -5.0, 3.0),
      (PageTurnEdge.bottom, 5.0, 3.0),
      (PageTurnEdge.left, -3.0, 5.0),
      (PageTurnEdge.right, 3.0, 5.0),
    ]) {
      expect(edge.apart(moved), (
        toward: toward,
        alongHinge: alongHinge,
      ), reason: edge.name);
    }
  });
}
