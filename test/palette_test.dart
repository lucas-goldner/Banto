import 'package:flutter/services.dart';
import 'package:banto/src/bridge/bridge_stub.dart';
import 'package:banto/src/models.dart';
import 'package:banto/src/palette.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const playUrl = 'https://play.google.com/console/u/0/developers/111/app/222/app-dashboard';

  Future<StubBridge> pump(WidgetTester tester, {String url = playUrl, List<PageItem> items = const []}) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final bridge = StubBridge(url: url, items: items);
    await tester.pumpWidget(BantoApp(bridge: bridge, japanese: false, brightness: Brightness.light));
    await tester.pumpAndSettle();
    return bridge;
  }

  testWidgets('typing filters and Enter opens the resolved URL', (tester) async {
    final bridge = await pump(tester);
    await tester.enterText(find.byKey(const Key('banto-query')), 'data safety');
    await tester.pumpAndSettle();
    expect(find.text('Data safety'), findsWidgets);
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();
    expect(bridge.opened.single.$1,
        'https://play.google.com/console/u/0/developers/111/app/222/app-content/data-privacy-security');
    expect(bridge.opened.single.$3, isFalse);
  });

  testWidgets('arrow keys move the selection', (tester) async {
    final bridge = await pump(tester);
    await tester.enterText(find.byKey(const Key('banto-query')), 'testing');
    await tester.pumpAndSettle();
    final state = tester.state<PaletteState>(find.byType(Palette));
    final second = state.results[1];
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();
    expect(bridge.opened.single.$1, contains(second.url.split('/').last.split('{').first));
  });

  testWidgets('ASC results from Play open in a new tab', (tester) async {
    final bridge = await pump(tester);
    await tester.enterText(find.byKey(const Key('banto-query')), 'phased release');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();
    expect(bridge.opened.single.$1, startsWith('https://appstoreconnect.apple.com'));
  });

  testWidgets('page items are revealed instead of navigating', (tester) async {
    final bridge = await pump(tester, items: const [PageItem(id: '42', text: 'Zebra settings xyz', kind: 'heading')]);
    await tester.enterText(find.byKey(const Key('banto-query')), 'zebra settings');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();
    expect(bridge.revealed, ['42']);
    expect(bridge.opened, isEmpty);
  });

  testWidgets('help articles open in a new tab', (tester) async {
    final bridge = await pump(tester);
    await tester.enterText(find.byKey(const Key('banto-query')), 'help data safety');
    await tester.pumpAndSettle();
    expect(find.text('Help'), findsWidgets);
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await tester.pumpAndSettle();
    expect(bridge.opened.single.$1, startsWith('https://support.google.com/'));
    expect(bridge.opened.single.$3, isTrue);
  });

  testWidgets('Help filter shows only help & docs', (tester) async {
    await pump(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final state = tester.state<PaletteState>(find.byType(Palette));
    expect(state.results, isNotEmpty);
    expect(state.results.every((e) => e.source == EntrySource.help), isTrue);
  });

  testWidgets('Escape closes', (tester) async {
    final bridge = await pump(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(bridge.closed, 1);
  });
}
