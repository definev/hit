import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hit/hit.dart';
import 'package:hit/src/hit_layer.dart';

Widget _box({double w = 40, double h = 40, Color color = Colors.blue}) {
  return ColoredBox(
    color: color,
    child: SizedBox(width: w, height: h),
  );
}

void main() {
  testWidgets('overflow hits survive keep-alive page restoration', (
    tester,
  ) async {
    final controller = PageController();
    addTearDown(controller.dispose);
    var taps = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: PageView(
          controller: controller,
          children: [
            _KeepAlive(
              child: HitScope(
                child: Center(
                  child: HitLayer(
                    behavior: HitTestBehavior.deferToChild,
                    hitChild: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => taps++,
                      child: const SizedBox(width: 48, height: 48),
                    ),
                    paintChild: const IgnorePointer(
                      child: SizedBox(width: 24, height: 24),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(),
            const SizedBox(),
          ],
        ),
      ),
    );

    final RenderHitLayer layer = tester.renderObject(find.byType(HitLayer));
    final position =
        tester.getTopLeft(find.byType(HitLayer)) + const Offset(-10, 12);
    await tester.tapAt(position);
    expect(taps, 1);

    for (var i = 0; i < 2; i++) {
      controller.jumpToPage(2);
      await tester.pumpAndSettle();
      expect(find.byType(HitLayer), findsNothing);

      controller.jumpToPage(0);
      await tester.pumpAndSettle();
      expect(tester.renderObject(find.byType(HitLayer)), same(layer));

      await tester.tapAt(position);
      expect(taps, i + 2);
    }
  });

  testWidgets('HitLayer translucent puts hitChild and paintChild on hit path', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: HitScope(
          child: Center(
            child: HitLayer(
              behavior: HitTestBehavior.translucent,
              hitChild: Listener(
                key: const Key('hit'),
                onPointerDown: (_) {},
                child: _box(w: 40, h: 40, color: Colors.red),
              ),
              paintChild: Listener(
                key: const Key('paint'),
                onPointerDown: (_) {},
                child: _box(w: 20, h: 20),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pump();
    final RenderHitLayer layer = tester.renderObject(find.byType(HitLayer));
    expect(layer.size, const Size(20, 20));

    final BoxHitTestResult result = BoxHitTestResult();
    expect(layer.hitTestDeferred(result, const Offset(10, 10)), isTrue);

    final targets = result.path.map((e) => e.target).toList();
    expect(targets.whereType<RenderPointerListener>().length, 2);
  });

  testWidgets('layout follows paintChild; hitChild can be larger', (
    tester,
  ) async {
    var hitTapped = false;

    await tester.pumpWidget(
      MaterialApp(
        home: HitScope(
          child: Center(
            child: HitLayer(
              alignment: Alignment.center,
              hitChild: GestureDetector(
                onTap: () => hitTapped = true,
                behavior: HitTestBehavior.opaque,
                child: const SizedBox(width: 48, height: 48),
              ),
              behavior: HitTestBehavior.deferToChild,
              paintChild: const IgnorePointer(
                child: ColoredBox(
                  color: Colors.blue,
                  child: SizedBox(width: 24, height: 24),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pump();
    expect(tester.getSize(find.byType(HitLayer)), const Size(24, 24));

    final topLeft = tester.getTopLeft(find.byType(HitLayer));
    await tester.tapAt(topLeft + const Offset(-10, 12));
    await tester.pump();
    expect(hitTapped, isTrue);
  });

  testWidgets('paintChild gesture wins when both have onTap', (tester) async {
    var hitTapped = false;
    var paintTapped = false;

    await tester.pumpWidget(
      MaterialApp(
        home: HitScope(
          child: Center(
            child: HitLayer(
              hitChild: GestureDetector(
                onTap: () => hitTapped = true,
                behavior: HitTestBehavior.translucent,
                child: _box(w: 80, h: 80, color: Colors.red),
              ),
              paintChild: GestureDetector(
                onTap: () => paintTapped = true,
                child: _box(w: 40, h: 40),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byType(HitLayer));
    await tester.pump();

    expect(paintTapped, isTrue);
    expect(hitTapped, isFalse);
  });

  testWidgets(
    'overflow without HitScope rejects positions outside layout',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: HitLayer(
              alignment: Alignment.center,
              hitChild: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (_) {},
                child: const SizedBox(width: 48, height: 48),
              ),
              paintChild: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: (_) {},
                child: const SizedBox(width: 24, height: 24),
              ),
            ),
          ),
        ),
      );

      // Debug asserts that a missing HitScope is a configuration error.
      final Object? error = tester.takeException();
      expect(error, isA<FlutterError>());
      expect('$error', contains('HitScope'));

      final RenderHitLayer layer = tester.renderObject(find.byType(HitLayer));
      expect(layer.size, const Size(24, 24));

      final BoxHitTestResult inside = BoxHitTestResult();
      expect(layer.hitTest(inside, position: const Offset(12, 12)), isTrue);

      final BoxHitTestResult outside = BoxHitTestResult();
      expect(layer.hitTest(outside, position: const Offset(-10, 12)), isFalse);
    },
  );

  testWidgets('computeDryLayout follows paintChild', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: HitScope(
          child: Center(
            child: HitLayer(
              hitChild: const SizedBox(width: 80, height: 80),
              paintChild: const SizedBox(width: 24, height: 36),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final RenderHitLayer layer = tester.renderObject(find.byType(HitLayer));
    expect(
      layer.getDryLayout(const BoxConstraints()),
      const Size(24, 36),
    );
  });
}

class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});

  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
