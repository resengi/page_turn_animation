import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:page_turn_animation/page_turn_animation.dart';
import 'package:page_turn_animation/src/view/page_turn_content.dart';

Widget page(BuildContext context, int index) => const SizedBox();

void main() {
  const single = PageTurnLayout.single();
  const book = PageTurnLayout.book();
  const withCover = PageTurnLayout.book(cover: true);

  /// The sides [content] has in [layout], of the first dozen.
  List<int> sidesOf(PageTurnContent content, PageTurnLayout layout) => [
    for (var side = -1; side < 12; side++)
      if (content.has(side, layout)) side,
  ];

  /// The position each of [content]'s pages is shown at in [layout].
  List<int> positionsOf(PageTurnContent content, PageTurnLayout layout) => [
    for (var page = 0; page < content.pageCount(layout); page++)
      content.positionOf(page, layout),
  ];

  /// The page counted at each of [content]'s positions in [layout].
  List<int> pagesAt(PageTurnContent content, PageTurnLayout layout) {
    final positions = content.positions(layout)!;
    return [
      for (var p = positions.first; p <= positions.last; p++)
        content.pageAt(p, layout),
    ];
  }

  group('five pages', () {
    const pages = PageTurnPages(5, page);

    test('one sheet at a time, lie one to a sheet, on its front', () {
      expect(sidesOf(pages, single), [0, 2, 4, 6, 8]);
      expect(positionsOf(pages, single), [0, 1, 2, 3, 4]);
      expect(pagesAt(pages, single), [0, 1, 2, 3, 4]);
    });

    test('in a book, lie two to a sheet from the back of the first, so the '
        'first two face each other and the last stands alone', () {
      expect(sidesOf(pages, book), [1, 2, 3, 4, 5]);
      expect(positionsOf(pages, book), [1, 1, 2, 2, 3]);
      expect(pagesAt(pages, book), [0, 2, 4]);
    });

    test('in a book with a cover, lie from the front of the first sheet, so '
        'the cover stands alone', () {
      expect(sidesOf(pages, withCover), [0, 1, 2, 3, 4]);
      expect(positionsOf(pages, withCover), [0, 1, 1, 2, 2]);
      expect(pagesAt(pages, withCover), [0, 1, 3]);
    });
  });

  group('three sheets', () {
    const sheets = PageTurnSheets(3, page, page);
    const plainBacks = PageTurnSheets(3, page, null);

    test('have both sides, but in the single layout no plain back, which the '
        'turning sheet draws', () {
      expect(sidesOf(sheets, single), [0, 1, 2, 3, 4, 5]);
      expect(sidesOf(sheets, book), [0, 1, 2, 3, 4, 5]);
      expect(sidesOf(plainBacks, single), [0, 2, 4]);
      expect(sidesOf(plainBacks, book), [0, 1, 2, 3, 4, 5]);
    });

    test('are counted by position, the number of sheets turned, whatever '
        'the cover', () {
      expect(positionsOf(sheets, single), [0, 1, 2]);
      for (final layout in [book, withCover]) {
        expect(positionsOf(sheets, layout), [0, 1, 2, 3]);
        expect(pagesAt(sheets, layout), [0, 1, 2, 3]);
      }
    });
  });
}
