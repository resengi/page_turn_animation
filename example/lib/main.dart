import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:page_turn_animation/page_turn_animation.dart';

void main() {
  runApp(const PageTurnExampleApp());
}

// =============================================================================
// The pages
// =============================================================================

/// The pages in a [PageTurnView], turned by dragging them, by tapping near
/// an edge, with the arrow keys, or with Next and Previous.
class BookViewer extends StatefulWidget {
  const BookViewer({this.book = false, super.key});

  /// Whether this is the Book tab: two facing pages, the first standing
  /// alone as the cover.
  final bool book;

  @override
  State<BookViewer> createState() => _BookViewerState();
}

class _BookViewerState extends State<BookViewer> {
  final PageTurnController _controller = PageTurnController();

  /// The Single Page tab's hinge, chosen above the page.
  PageTurnEdge _hinge = PageTurnEdge.left;

  /// Whether the Single Page tab's sheets have backs of their own, chosen
  /// above the page, or plain paper.
  bool _backs = false;

  /// Whether a drag started near a page's free edge holds the free edge,
  /// chosen above the pages: within a fifth of the page from it, the edge
  /// catches up with the finger.
  bool _holdEdge = false;

  /// How the reader's drag turns the pages.
  PageTurnDrag get _drag =>
      _holdEdge ? const PageTurnDrag(freeEdgeGrip: 0.3) : const PageTurnDrag();

  /// The edge the pages turn over: on the Book tab, the spine of a book read
  /// left to right.
  PageTurnEdge get _edge => widget.book ? PageTurnEdge.left : _hinge;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// The pages. The drag is the view's own; the taps are this app's, a
  /// widget around the view that turns its pages through the controller.
  Widget _buildPages() {
    final pages = TapToTurn(
      controller: _controller,
      edge: _edge,
      child: widget.book
          ? PageTurnView.builder(
              controller: _controller,
              edge: _edge,
              drag: _drag,
              layout: const PageTurnLayout.book(cover: true),
              itemCount: _pages.length,
              // A page is half as wide, and a left-hand page has the spine
              // at its right.
              itemBuilder: (context, index) =>
                  _PageCard(_pages[index], width: 320, spine: index.isOdd),
            )
          // One sheet at a time: a page on each sheet's front, and on its
          // back a widget of this app's or plain paper.
          : PageTurnView.sheets(
              controller: _controller,
              edge: _edge,
              drag: _drag,
              // The package's standard style, with plain paper
              // paper-coloured.
              style: const PageTurnStyle(backgroundColor: _Palette.reverse),
              sheetCount: _pages.length,
              frontBuilder: (context, index) =>
                  _PageCard(_pages[index], width: 560, spine: false),
              backBuilder: _backs
                  ? (context, index) => _SheetBack(_pages[index])
                  : null,
            ),
    );
    // The single page is a sheet of paper's shape, as large as fits; the
    // book's two pages take the whole space.
    if (widget.book) return pages;
    return Center(
      child: AspectRatio(aspectRatio: 1 / math.sqrt2, child: pages),
    );
  }

  /// The viewer: the pages with the hinge chooser above them and the page
  /// indicator and buttons below. The arrow keys are this app's too: a
  /// widget around the whole viewer, so that they turn the pages wherever
  /// the keyboard focus is in it.
  @override
  Widget build(BuildContext context) {
    return KeysToTurn(
      controller: _controller,
      edge: _edge,
      child: _buildViewer(context),
    );
  }

  Widget _buildViewer(BuildContext context) {
    final small = _smallText(context);
    final vertical = _edge == PageTurnEdge.top || _edge == PageTurnEdge.bottom;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            children: [
              Text(
                widget.book
                    ? 'Drag the right-hand page from anywhere toward the spine '
                          'to turn forward, or the left-hand page to turn '
                          'back.'
                    : 'Choose the hinge, then drag the page from anywhere '
                          'toward it.',
                style: small,
                textAlign: TextAlign.center,
              ),
              if (!widget.book) ...[
                const SizedBox(height: 8),
                SegmentedButton<PageTurnEdge>(
                  segments: const [
                    ButtonSegment(value: PageTurnEdge.top, label: Text('Top')),
                    ButtonSegment(
                      value: PageTurnEdge.bottom,
                      label: Text('Bottom'),
                    ),
                    ButtonSegment(
                      value: PageTurnEdge.left,
                      label: Text('Left'),
                    ),
                    ButtonSegment(
                      value: PageTurnEdge.right,
                      label: Text('Right'),
                    ),
                  ],
                  selected: {_hinge},
                  showSelectedIcon: false,
                  onSelectionChanged: (hinges) =>
                      setState(() => _hinge = hinges.single),
                  style: ButtonStyle(
                    backgroundColor: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.selected)
                          ? _Palette.light
                          : null,
                    ),
                    foregroundColor: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.selected)
                          ? _Palette.desk
                          : _Palette.light,
                    ),
                    side: const WidgetStatePropertyAll(
                      BorderSide(color: _Palette.muted),
                    ),
                  ),
                ),
              ],
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 16,
                children: [
                  if (!widget.book)
                    _Toggle(
                      'Backs of their own',
                      value: _backs,
                      onChanged: (backs) => setState(() => _backs = backs),
                    ),
                  _Toggle(
                    'Hold the edge',
                    value: _holdEdge,
                    onChanged: (hold) => setState(() => _holdEdge = hold),
                  ),
                ],
              ),
            ],
          ),
        ),

        // Page area, with room around it across the turn: a turning page is
        // seen larger the higher it rises, up to a third larger.
        Expanded(
          child: Padding(
            padding: vertical
                ? const EdgeInsets.symmetric(vertical: 8)
                : const EdgeInsets.symmetric(horizontal: 16),
            child: FractionallySizedBox(
              widthFactor: vertical ? 0.8 : null,
              heightFactor: vertical ? null : 0.8,
              child: _buildPages(),
            ),
          ),
        ),

        // Page indicator and Previous / Next, each on while the controller
        // has pages that way.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: ListenableBuilder(
            listenable: _controller,
            builder: (context, _) {
              final page = _controller.page;
              return Row(
                children: [
                  FilledButton.tonalIcon(
                    onPressed: _controller.hasPreviousPage
                        ? _controller.previousPage
                        : null,
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('Previous'),
                  ),
                  Expanded(
                    child: Text(
                      '${page + 1} / ${_pages.length}',
                      style: small,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: _controller.hasNextPage
                        ? _controller.nextPage
                        : null,
                    icon: const Icon(Icons.arrow_forward),
                    label: const Text('Next'),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// This app's own controls
// =============================================================================

/// Turns the pages of the [PageTurnView] in [child] on a tap: back in the
/// part of the view on the side of the edge its pages turn over, and forward
/// in the part on the opposite side. In the book layout those are the outer
/// parts of the two pages. A tap anywhere else, or on a widget in a page that
/// takes taps itself, turns nothing.
class TapToTurn extends StatelessWidget {
  const TapToTurn({
    required this.controller,
    required this.edge,
    required this.child,
    this.fraction = 0.25,
    super.key,
  });

  /// Turns the pages.
  final PageTurnController controller;

  /// The edge the view's pages turn over.
  final PageTurnEdge edge;

  /// The view.
  final Widget child;

  /// The share of the view, on the side of [edge] and on the opposite side,
  /// that turns a page when tapped.
  final double fraction;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTapUp: (details) {
        // The controller turns pages only while it controls one view.
        if (!controller.isAttached) return;
        final size = context.size!;
        final tap = details.localPosition;
        // How far the tap is from the view's side of the edge, as a share of
        // the view.
        final fromEdge = switch (edge) {
          PageTurnEdge.left => tap.dx / size.width,
          PageTurnEdge.right => 1 - tap.dx / size.width,
          PageTurnEdge.top => tap.dy / size.height,
          PageTurnEdge.bottom => 1 - tap.dy / size.height,
        };
        if (fromEdge <= fraction) {
          controller.previousPage();
        } else if (fromEdge >= 1 - fraction) {
          controller.nextPage();
        }
      },
      child: child,
    );
  }
}

/// Turns the pages [controller] controls with the arrow keys while the
/// keyboard focus is in [child]: the arrow that points away from the edge the
/// pages turn over turns forward, and the arrow that points toward it turns
/// back. A key held down makes one turn, and the arrow keys do nothing else
/// there: none moves the keyboard focus. [child] takes the keyboard focus
/// when it is first shown.
class KeysToTurn extends StatefulWidget {
  const KeysToTurn({
    required this.controller,
    required this.edge,
    required this.child,
    super.key,
  });

  /// Turns the pages.
  final PageTurnController controller;

  /// The edge the pages turn over.
  final PageTurnEdge edge;

  /// What the keyboard focus is in while the arrow keys turn the pages.
  final Widget child;

  @override
  State<KeysToTurn> createState() => _KeysToTurnState();
}

class _KeysToTurnState extends State<KeysToTurn> {
  static const _arrows = [
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
  ];

  final FocusNode _keyboard = FocusNode();

  @override
  void initState() {
    super.initState();
    _keyboard.requestFocus();
  }

  @override
  void dispose() {
    _keyboard.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (back, forward) = switch (widget.edge) {
      PageTurnEdge.left => (
        LogicalKeyboardKey.arrowLeft,
        LogicalKeyboardKey.arrowRight,
      ),
      PageTurnEdge.right => (
        LogicalKeyboardKey.arrowRight,
        LogicalKeyboardKey.arrowLeft,
      ),
      PageTurnEdge.top => (
        LogicalKeyboardKey.arrowUp,
        LogicalKeyboardKey.arrowDown,
      ),
      PageTurnEdge.bottom => (
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.arrowUp,
      ),
    };
    // The controller turns pages only while it controls one view.
    final controller = widget.controller;
    void turn(Future<void> Function() by) {
      if (controller.isAttached) by();
    }

    return CallbackShortcuts(
      bindings: {
        SingleActivator(back, includeRepeats: false): () =>
            turn(controller.previousPage),
        SingleActivator(forward, includeRepeats: false): () =>
            turn(controller.nextPage),
        // Every arrow key is taken, a held key's repeats and the arrows the
        // hinge does not use among them, so that none moves the keyboard
        // focus out of the child.
        for (final arrow in _arrows) SingleActivator(arrow): () {},
      },
      child: Focus(focusNode: _keyboard, child: widget.child),
    );
  }
}

// =============================================================================
// App
// =============================================================================

/// Example app for the page_turn_animation package: a few pages in a
/// [PageTurnView]. The Single Page tab shows one sheet at a time, turned over
/// the hinge chosen above it, with plain backs or backs of their own; the
/// Book tab shows two facing pages, turned over the spine.
class PageTurnExampleApp extends StatelessWidget {
  const PageTurnExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'page_turn_animation demo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.brown,
        useMaterial3: true,
        scaffoldBackgroundColor: _Palette.desk,
        appBarTheme: const AppBarTheme(
          backgroundColor: _Palette.bar,
          foregroundColor: _Palette.light,
        ),
      ),
      home: const ExampleHome(),
    );
  }
}

/// The app's colours: a desk, its bar, and light and muted text on them.
abstract final class _Palette {
  static const desk = Color(0xFF3E2723);
  static const bar = Color(0xFF4E342E);
  static const light = Color(0xFFEFEBE9);
  static const muted = Color(0xFFBCAAA4);
  static const spine = Color(0xFF6D4C41);
  static const reverse = Color(0xFFFAF3E8);
}

/// The two tabs.
class ExampleHome extends StatelessWidget {
  const ExampleHome({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Page Turn Animation'),
          bottom: const TabBar(
            labelColor: _Palette.light,
            unselectedLabelColor: _Palette.muted,
            indicatorColor: _Palette.light,
            tabs: [
              Tab(text: 'Single Page'),
              Tab(text: 'Book'),
            ],
          ),
        ),
        // Drags turn pages, so the tabs do not swipe.
        body: const TabBarView(
          physics: NeverScrollableScrollPhysics(),
          children: [BookViewer(), BookViewer(book: true)],
        ),
      ),
    );
  }
}

// =============================================================================
// Page content
// =============================================================================

class BookPage {
  const BookPage({
    required this.title,
    required this.body,
    required this.color,
    required this.icon,
  });

  final String title;
  final String body;
  final Color color;
  final IconData icon;
}

const List<BookPage> _pages = [
  BookPage(
    title: 'Page Turn Animation',
    body:
        'Drag this page toward its hinge to turn it. Let go about a third of '
        'the way there and the page turns on; before that it falls back. A '
        'flick decides by its direction.',
    color: Color(0xFFFFF3E0),
    icon: Icons.auto_stories,
  ),
  BookPage(
    title: 'Turn From Anywhere',
    body:
        'The page follows your finger from wherever you start to drag it: '
        'pulled straight, the spot you hold stays under your finger. Pull at '
        'a slant and the page leans toward your pull. Drag the other way to '
        'turn back.',
    color: Color(0xFFE8F5E9),
    icon: Icons.touch_app,
  ),
  BookPage(
    title: 'Any Edge',
    body:
        'On the Single Page tab, choose the hinge above the page: top for a '
        'notepad or wall calendar, bottom for a pad bound at the bottom, left '
        'for a book read left to right, right for one read right to left. '
        'Left to itself, PageTurnView takes the hinge from the reading '
        'direction.',
    color: Color(0xFFE1F5FE),
    icon: Icons.swap_horiz,
  ),
  BookPage(
    title: 'One Page or Two',
    body:
        'The Book tab lays these pages out as an open book with '
        'PageTurnLayout.book: two pages face each other, and a page you turn '
        'lands on the facing side with the next page on its back. Drag the '
        'left-hand page to turn back. The first page can stand alone as a '
        'cover. On the Single Page tab, each sheet can have a back of its '
        'own, seen as it turns.',
    color: Color(0xFFF3E5F5),
    icon: Icons.menu_book,
  ),
  BookPage(
    title: 'Your Own Controls',
    body:
        'Tap the outer quarter on either side, press the arrow keys, or use '
        'Next and Previous. Each is a small piece of this example\'s own '
        'code that turns the view\'s pages through a PageTurnController. '
        'Write your own the same way.',
    color: Color(0xFFE0F2F1),
    icon: Icons.tune,
  ),
  BookPage(
    title: 'Light and Shadow',
    body:
        'The page casts its shadow as from a lamp over the hinge, on the page '
        'beneath and on where it lands, and is shaded where it turns away '
        'from the light. PageTurnStyle sets the shadows\' opacity and '
        'softness and the lamp\'s distance; an opacity of 0 turns the shadows '
        'off.',
    color: Color(0xFFFFF8E1),
    icon: Icons.light_mode,
  ),
];

/// The style of the viewer's own text around the pages.
TextStyle? _smallText(BuildContext context) =>
    Theme.of(context).textTheme.bodySmall?.copyWith(color: _Palette.muted);

/// A setting of the viewer's: [label] and a switch.
class _Toggle extends StatelessWidget {
  const _Toggle(this.label, {required this.value, required this.onChanged});

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: _smallText(context)),
        Switch(value: value, onChanged: onChanged),
      ],
    );
  }
}

/// The back of a sheet whose front is [page]: its icon and title, faint, on
/// the paper's colour.
class _SheetBack extends StatelessWidget {
  const _SheetBack(this.page);

  final BookPage page;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _Palette.reverse,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(page.icon, size: 56, color: Colors.brown.shade200),
              const SizedBox(height: 12),
              Text(
                'The back of "${page.title}"',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(color: Colors.brown.shade300),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One page: its icon, title and text on its colour, inside a margin of 7%
/// of the page's width, at most 32. The text is laid out as wide as the
/// margin leaves, but at least 220 and at most [width], and scaled down to
/// fit. With [spine], the book's spine is drawn along its right side.
class _PageCard extends StatelessWidget {
  const _PageCard(this.page, {required this.width, required this.spine});

  final BookPage page;
  final double width;
  final bool spine;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: spine
            ? const Border(right: BorderSide(color: _Palette.spine, width: 2))
            : null,
      ),
      child: ColoredBox(
        color: page.color,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final margin = math.min(32.0, constraints.maxWidth * 0.07);
            return Padding(
              padding: EdgeInsets.all(margin),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: (constraints.maxWidth - 2 * margin).clamp(
                      220,
                      width,
                    ),
                    child: _content(text),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _content(TextTheme text) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(page.icon, size: 56, color: Colors.brown.shade400),
        const SizedBox(height: 20),
        Text(
          page.title,
          textAlign: TextAlign.center,
          style: text.headlineMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: Colors.brown.shade800,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          page.body,
          textAlign: TextAlign.center,
          style: text.bodyLarge?.copyWith(
            color: Colors.brown.shade700,
            height: 1.6,
          ),
        ),
      ],
    );
  }
}
