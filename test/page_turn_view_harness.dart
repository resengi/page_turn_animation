import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:page_turn_animation/page_turn_animation.dart';
import 'package:page_turn_animation/src/view/page_turn_drag_turn.dart';

/// A view with the settings the package gives one, from which the tests' own
/// view takes those a test does not set.
const _standard = PageTurnView.builder(itemCount: 0, itemBuilder: _noPage);

Widget _noPage(BuildContext context, int index) => const SizedBox();

/// A page that records each time its state is created.
class TestPage extends StatefulWidget {
  const TestPage(this.index, this.created, {super.key});

  final int index;
  final List<int> created;

  @override
  State<TestPage> createState() => _TestPageState();
}

class _TestPageState extends State<TestPage> {
  @override
  void initState() {
    super.initState();
    widget.created.add(widget.index);
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFFFFFFFF),
      child: Center(child: Text('Page ${widget.index}')),
    );
  }
}

/// Owns the controller of the view that [builder] builds with it, and
/// disposes it when it goes from the tree, in the frame the view goes.
class Reader extends StatefulWidget {
  const Reader({required this.builder, super.key});

  final Widget Function({PageTurnController? controller}) builder;

  @override
  State<Reader> createState() => _ReaderState();
}

class _ReaderState extends State<Reader> {
  final PageTurnController _controller = PageTurnController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(controller: _controller);
}

/// Adds [index] to [painted] each time it paints.
class PaintLog extends CustomPainter {
  PaintLog(this.index, this.painted);

  final int index;
  final List<int> painted;

  @override
  void paint(Canvas canvas, Size size) => painted.add(index);

  @override
  bool shouldRepaint(PaintLog oldDelegate) => false;
}

/// A widget whose layer is a platform view's, which cannot be made into a
/// picture.
class PlatformViewStandIn extends LeafRenderObjectWidget {
  const PlatformViewStandIn({super.key});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPlatformViewStandIn();
}

class _RenderPlatformViewStandIn extends RenderBox {
  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void paint(PaintingContext context, Offset offset) {
    context.addLayer(PlatformViewLayer(rect: offset & size, viewId: 1));
  }
}

/// Counts the pictures made from now to the end of the test: how many of
/// them are held, not yet disposed, and the most held at once.
({int Function() held, int Function() most}) trackPictures() {
  final made = <ui.Image>[];
  int held() => made.where((picture) => !picture.debugDisposed).length;
  // The most are held as one is made.
  var most = 0;
  void track(ObjectEvent event) {
    if (event is ObjectCreated && event.object is ui.Image) {
      made.add(event.object as ui.Image);
      most = math.max(most, held());
    }
  }

  FlutterMemoryAllocations.instance.addListener(track);
  addTearDown(() => FlutterMemoryAllocations.instance.removeListener(track));
  return (held: held, most: () => most);
}

/// The indices of the pages whose state has been created, in order.
late List<int> created;

/// The pages [PageTurnView.onPageChanged] has been called with, in order.
late List<int> changed;

/// Starts each test of the file that calls it with nothing in [created] and
/// nothing in [changed].
void useViewHarness() {
  setUp(() {
    created = [];
    changed = [];
  });
}

/// A controller on [initialPage], disposed when the test ends.
PageTurnController controllerOn([int initialPage = 0]) {
  final controller = PageTurnController(initialPage: initialPage);
  addTearDown(controller.dispose);
  return controller;
}

/// The view the tests build, of [itemCount] pages that say their number.
/// The settings a test does not give are the view's own ([_standard]), and
/// its drag the standard one. It tells [onPageChanged] of the page shown,
/// or without one adds the page to [changed].
Widget view({
  int itemCount = 5,
  PageTurnController? controller,
  ValueChanged<int>? onPageChanged,
  ValueChanged<PageTurnStartDetails>? onTurnStart,
  ValueChanged<PageTurnEndDetails>? onTurnEnd,
  PageTurnEdge? edge,
  PageTurnLayout? layout,
  PageTurnDrag? drag = const PageTurnDrag(),
  double Function(int page)? maxTurnTo,
  int? preloadPages,
  Duration? duration,
  Curve? curve,
  PageTurnStyle? style,
  TextDirection textDirection = TextDirection.ltr,
  IndexedWidgetBuilder? itemBuilder,
}) {
  return Directionality(
    textDirection: textDirection,
    child: PageTurnView.builder(
      itemCount: itemCount,
      itemBuilder: itemBuilder ?? (context, index) => TestPage(index, created),
      controller: controller,
      onPageChanged: onPageChanged ?? changed.add,
      onTurnStart: onTurnStart,
      onTurnEnd: onTurnEnd,
      edge: edge,
      layout: layout ?? _standard.layout,
      drag: drag,
      maxTurnTo: maxTurnTo,
      preloadPages: preloadPages ?? _standard.preloadPages,
      duration: duration ?? _standard.duration,
      curve: curve ?? _standard.curve,
      style: style ?? _standard.style,
    ),
  );
}

/// Expects [turn], a turn asked of a controller, to turn nothing: the future
/// it gives is complete before a frame is drawn, and an animation runs after
/// it just where one ran before it, as a turn in progress does.
Future<void> expectNoTurn(
  WidgetTester tester,
  Future<void> Function() turn,
) async {
  final running = tester.hasRunningAnimations;
  var complete = false;
  turn().then((_) => complete = true);
  await tester.idle();
  expect(complete, isTrue);
  expect(tester.hasRunningAnimations, running);
}

/// Finds the page at [index] where it is shown, or also where it is built
/// out of sight.
Finder page(int index, {bool outOfSight = false}) =>
    find.text('Page $index', skipOffstage: !outOfSight);

/// Finds the screen reader nodes that offer [action].
FinderBase<SemanticsNode> offering(SemanticsAction action) => find.semantics
    .byPredicate((node) => node.getSemanticsData().hasAction(action));

// The test view is 800 by 600: over a left or right hinge the page is 800
// long, and over a top or bottom one 600. A view left to itself turns its
// pages over its left edge, so that its hinge is far from [nearTheRight].
const middle = Offset(400, 300);
const nearTheRight = Offset(700, 300);
const nearTheLeft = Offset(100, 300);
const slowly = Duration(milliseconds: 1500);
const atRest = Duration(seconds: 1);

/// Has the view accept a drag at [at], then pulls the finger by [by] in
/// ten steps over [slowly], drawing a frame after each. Gives the finger and
/// the time of its last move.
///
/// The finger presses the page [claim] before [at] and comes to it in equal
/// steps of at most 10. A claim of 20 along the page, or 40 across it, has
/// the view accept the drag on the last of them. [claim] defaults to 20
/// along the page of a left or right hinge, the way [by] goes. The drag
/// grips the page where the view accepts it, at [at].
Future<(TestGesture, Duration)> pull(
  WidgetTester tester,
  Offset at,
  Offset by, {
  Offset? claim,
}) async {
  assert(claim != null || by.dx != 0, 'A pull up or down needs its claim.');
  claim ??= Offset(20 * by.dx.sign, 0);
  final gesture = await tester.startGesture(at - claim);
  final step = slowly ~/ 10;
  var time = Duration.zero;
  final steps = (claim.distance / 10).ceil();
  for (var come = 0; come < steps; come++) {
    time += step;
    await gesture.moveBy(claim / steps.toDouble(), timeStamp: time);
  }
  for (var moved = 0; moved < 10; moved++) {
    time += step;
    await gesture.moveBy(by / 10, timeStamp: time);
    await tester.pump();
  }
  return (gesture, time);
}

/// Pans a trackpad at [at] by [by] in ten steps over [slowly], drawing a
/// frame after each. Gives the trackpad and the time of its last move.
Future<(TestGesture, Duration)> pan(
  WidgetTester tester,
  Offset at,
  Offset by,
) async {
  final trackpad = await tester.createGesture(kind: PointerDeviceKind.trackpad);
  await trackpad.panZoomStart(at);
  var time = Duration.zero;
  for (var step = 1; step <= 10; step++) {
    time += slowly ~/ 10;
    await trackpad.panZoomUpdate(at, pan: by * (step / 10), timeStamp: time);
    await tester.pump();
  }
  return (trackpad, time);
}

/// Pulls the page as [pull] does, holds the finger still and lets go, so
/// the release is not a flick, then lets the turn run to its end.
Future<void> pullAndLetGo(
  WidgetTester tester,
  Offset at,
  Offset by, {
  Offset? claim,
}) async {
  final (gesture, time) = await pull(tester, at, by, claim: claim);
  await gesture.up(timeStamp: time + atRest);
  await tester.pumpAndSettle();
}

/// Moves [gesture] by [by] three times, ten milliseconds apart, from
/// [time], and lets go at once: a flick. Then lets the turn run to its end.
Future<void> flick(
  WidgetTester tester,
  TestGesture gesture,
  Offset by,
  Duration time,
) async {
  for (var moved = 0; moved < 3; moved++) {
    time += const Duration(milliseconds: 10);
    await gesture.moveBy(by, timeStamp: time);
  }
  await gesture.up(timeStamp: time);
  await tester.pumpAndSettle();
}

/// The pixels drawn inside the [RepaintBoundary] with [key], [pixelRatio]
/// to a logical pixel.
Future<Uint8List> pixelsOf(
  WidgetTester tester,
  GlobalKey key, {
  double pixelRatio = 1,
}) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  late ByteData bytes;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: pixelRatio);
    bytes = (await image.toByteData())!;
    image.dispose();
  });
  return bytes.buffer.asUint8List();
}

/// The pixels of [view] while the finger holds its page after the [pull]
/// at [at] by [by], claimed by [claim].
Future<Uint8List> heldPixels(
  WidgetTester tester,
  Widget view,
  Offset at,
  Offset by, {
  Offset? claim,
}) async {
  final key = GlobalKey();
  await tester.pumpWidget(RepaintBoundary(key: key, child: view));
  final (gesture, time) = await pull(tester, at, by, claim: claim);
  final pixels = await pixelsOf(tester, key);
  await gesture.up(timeStamp: time + atRest);
  await tester.pumpAndSettle();
  await tester.pumpWidget(const SizedBox());
  return pixels;
}

/// A page in a colour of its own. The test font draws every character as
/// the same box, so pages of text alone look alike.
Widget tinted(BuildContext context, int index) =>
    ColoredBox(color: Color(0xFF203050 + 0x302010 * index));

/// A page in a colour of its own with a box off its centre, which shows
/// which page a picture is of and which way round it is drawn.
Widget markedPage(int index) => ColoredBox(
  color: Color(0xFF203050 + 0x302010 * index),
  child: const Align(
    alignment: Alignment(-0.6, -0.4),
    child: SizedBox(
      width: 120,
      height: 80,
      child: ColoredBox(color: Color(0xFFE0C040)),
    ),
  ),
);

Widget marked(BuildContext context, int index) => markedPage(index);

/// The turn the view's drag gives the test view's page, turned over its left
/// edge with [style], in the [pull] at [at] by [by]: gripped at [at], where
/// the view claims it, then moved by [by] in ten moves. Gives the drag, and
/// the progress and lean of its last move.
(PageTurnDragTurn, ({double progress, double leanAngle})) dragged(
  Offset at,
  Offset by, {
  PageTurnStyle style = const PageTurnStyle(),
}) {
  const page = Rect.fromLTWH(0, 0, 800, 600);
  final drag = PageTurnDragTurn.begin(
    edge: PageTurnEdge.left,
    towardHinge: true,
    completionAngle: PageTurnInputs.standardCompletionAngle,
    page: page,
    grip: at,
    style: style,
    freeEdgeGrip: 0,
  );
  ({double progress, double leanAngle}) turn = (
    progress: 0,
    leanAngle: PageTurnInputs.standardLeanAngle,
  );
  for (var moved = 0; moved < 10; moved++) {
    turn = drag.move(by / 10, page.size, const PageTurnDrag(), style);
  }
  return (drag, turn);
}

/// The pixels of a view of 800 by 600 as the engine draws a turn in it:
/// the widgets that lie [flat] and over them, in [box], a
/// [PageTurnAnimation] of pictures of the page on the sheet's [face] and
/// of the page on its [back].
Future<Uint8List> engineFrame(
  WidgetTester tester, {
  required Widget flat,
  required Widget face,
  required double progress,
  Widget? back,
  Rect box = const Rect.fromLTWH(0, 0, 800, 600),
  PageTurnDirection direction = PageTurnDirection.forward,
  PageTurnEdge edge = PageTurnEdge.left,
  double completionAngle = PageTurnInputs.standardCompletionAngle,
  double fingerStart = PageTurnInputs.standardFingerStart,
  double fingerAcross = PageTurnInputs.standardFingerAcross,
  double leanAngle = PageTurnInputs.standardLeanAngle,
  PageTurnStyle style = const PageTurnStyle(),
}) async {
  Future<ui.Image> pictureOf(Widget page) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      Center(
        child: SizedBox.fromSize(
          size: box.size,
          child: RepaintBoundary(key: key, child: page),
        ),
      ),
    );
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final picture = boundary.toImageSync(
      pixelRatio: tester.view.devicePixelRatio,
    );
    addTearDown(picture.dispose);
    return picture;
  }

  final facePicture = await pictureOf(face);
  final backPicture = back == null ? null : await pictureOf(back);
  final key = GlobalKey();
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: RepaintBoundary(
        key: key,
        child: Stack(
          children: [
            Positioned.fill(child: flat),
            Positioned.fromRect(
              rect: box,
              child: PageTurnAnimation(
                image: facePicture,
                backImage: backPicture,
                animation: AlwaysStoppedAnimation(progress),
                direction: direction,
                edge: edge,
                completionAngle: completionAngle,
                fingerStart: fingerStart,
                fingerAcross: fingerAcross,
                leanAngle: leanAngle,
                style: style,
              ),
            ),
          ],
        ),
      ),
    ),
  );
  final pixels = await pixelsOf(tester, key);
  await tester.pumpWidget(const SizedBox());
  return pixels;
}

/// A page of one round shape, whose edge shows how sharp and how stretched
/// a picture of the page is. It paints the same on any screen, so it is
/// repainted only where the view repaints it.
Widget round(BuildContext context, int index) =>
    const CustomPaint(painter: _Round(), child: SizedBox.expand());

class _Round extends CustomPainter {
  const _Round();

  @override
  void paint(Canvas canvas, Size size) {
    final inside = (Offset.zero & size).deflate(40.5);
    canvas.drawCircle(
      inside.center,
      inside.shortestSide / 2,
      Paint()..color = const Color(0xFF204080),
    );
  }

  @override
  bool shouldRepaint(_Round oldDelegate) => false;
}

/// A page of sixty lines that scrolls [direction].
Widget lines(
  int index, {
  Axis direction = Axis.vertical,
  ScrollController? controller,
}) {
  return ListView(
    scrollDirection: direction,
    controller: controller,
    children: [
      for (var line = 0; line < 60; line++)
        SizedBox(width: 200, height: 40, child: Text('Page $index line $line')),
    ],
  );
}

/// The view, first in a list that scrolls [direction] under [list]: 600 by
/// 600 in a list that scrolls sideways, 800 by 400 in one that scrolls up
/// and down.
Widget viewInList(
  ScrollController list,
  Axis direction, {
  PageTurnDrag? drag = const PageTurnDrag(),
  PageTurnController? controller,
  double Function(int page)? maxTurnTo,
}) {
  return Directionality(
    textDirection: TextDirection.ltr,
    child: ListView(
      controller: list,
      scrollDirection: direction,
      children: [
        SizedBox(
          width: 600,
          height: 400,
          child: PageTurnView.builder(
            itemCount: 5,
            itemBuilder: (context, index) => TestPage(index, created),
            controller: controller,
            onPageChanged: changed.add,
            drag: drag,
            maxTurnTo: maxTurnTo,
          ),
        ),
        const SizedBox(width: 1200, height: 1200),
      ],
    ),
  );
}

/// A page that loops an animation over a second, saying how far through it
/// is.
class Looping extends StatefulWidget {
  const Looping(this.index, {super.key});

  final int index;

  @override
  State<Looping> createState() => _LoopingState();
}

class _LoopingState extends State<Looping> with SingleTickerProviderStateMixin {
  late final _loop = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  );

  @override
  void initState() {
    super.initState();
    _loop.repeat();
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _loop,
    builder: (context, _) =>
        Text('Page ${widget.index} at ${_loop.value.toStringAsFixed(2)}'),
  );
}

/// What [Looping] page [index] says, shown or out of sight.
String? looped(int index) => find
    .textContaining('Page $index at', skipOffstage: false)
    .evaluate()
    .map((element) => (element.widget as Text).data)
    .singleOrNull;
