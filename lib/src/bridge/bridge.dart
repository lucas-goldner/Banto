/// Connection between the Flutter UI and the browser extension.
///
/// On the web build this talks to `web/bridge.js`; elsewhere (unit and
/// widget tests) a stub with canned data is used.
library;

import '../models.dart';

export 'bridge_stub.dart' if (dart.library.js_interop) 'bridge_web.dart';

/// How the palette is being shown.
enum BridgeMode {
  /// In an iframe overlay inside a console page (the normal case).
  overlay,

  /// As a regular extension tab (toolbar click on a non-console page).
  tab,

  /// Plain `flutter run` / tests, with mock data.
  dev,
}

class BridgeInit {
  const BridgeInit({required this.mode, required this.url});
  final BridgeMode mode;
  final String url;
}

abstract class Bridge {
  Future<BridgeInit> init();
  Future<List<PageItem>> pageIndex();
  Future<List<LearnedLink>> learned();

  /// Scrolls to and highlights an element from [pageIndex].
  Future<void> reveal(String itemId);

  /// Navigates to [url], then scrolls to the first matching [anchors] text.
  Future<void> open(String url, {List<String> anchors = const [], bool newTab = false});

  /// Hides the overlay (or closes the tab).
  void close();

  /// Called each time the overlay is shown again, with the page's new URL.
  void onShow(void Function(String url) callback);
}
