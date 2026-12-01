# Page Turn Animation — Example

A demo app for the `page_turn_animation` package: a few pages in a
`PageTurnView`, to turn by dragging them, by tapping near an edge, with the
arrow keys, or with Next and Previous. It runs live, built from the latest
release, at [www.resengi.io/page_turn_animation](https://www.resengi.io/page_turn_animation/).

## Running the Example

The example needs Flutter 3.47 or later. Its web folder is checked in, so
from the example directory `flutter run -d chrome` runs it as it is. Its other
platform folders are not: create those you run on (`--empty` keeps
`flutter create` from adding a test of its own), then run it:

```bash
flutter create --empty --platforms=android,ios .
flutter run
```

## What It Demonstrates

- **Single Page**: one page at a time, turned over the hinge chosen above it
  (top, bottom, left or right). With `PageTurnView.sheets`, a switch above the
  page gives each sheet a back of its own, seen as it turns, in place of
  plain paper.
- **Book**: the same pages as an open book, with `PageTurnLayout.book`: two
  facing pages, the first standing alone as the cover. A page turned lands on
  the facing side with the next page on its back, and the left-hand page can be
  dragged back.
- **Dragging**, which is the view's own: a page the drag holds follows the
  finger from where the view claims the drag, and leans toward a pull at a
  slant.
- **Hold the edge**, a switch on both tabs: with
  `PageTurnDrag(freeEdgeGrip: 0.2)`, a drag started within a fifth of the page
  from its free edge holds the free edge, which catches up with the finger,
  fast at first and slowing as it arrives.
- **Controls of the app's own**, each a small widget in `lib/main.dart` that
  turns the view's pages through a `PageTurnController`:
  - `TapToTurn`, around the view: a tap in the quarter of the view on the
    side of the hinge's edge turns back, and one in the opposite quarter turns
    forward.
  - `KeysToTurn`, around the whole viewer: the arrow keys turn the pages, one
    turn a press, wherever the keyboard focus is in it, and do nothing else
    there.
  - Next and Previous buttons, each on while the controller has pages that way
    (`hasNextPage`, `hasPreviousPage`), with a page indicator that listens to
    the controller.
