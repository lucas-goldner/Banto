import '../models.dart';
import 'bridge.dart';

Bridge createBridge() => StubBridge();

/// Canned data for tests and non-web runs.
class StubBridge implements Bridge {
  StubBridge({this.url = '', this.items = const [], this.links = const []});

  final String url;
  final List<PageItem> items;
  final List<LearnedLink> links;
  final opened = <(String, List<String>, bool)>[];
  final revealed = <String>[];
  var closed = 0;
  void Function(String url)? _onShow;

  @override
  Future<BridgeInit> init() async => BridgeInit(mode: BridgeMode.dev, url: url);

  @override
  Future<List<PageItem>> pageIndex() async => items;

  @override
  Future<List<LearnedLink>> learned() async => links;

  @override
  Future<void> reveal(String itemId) async => revealed.add(itemId);

  @override
  Future<void> open(String url, {List<String> anchors = const [], bool newTab = false}) async =>
      opened.add((url, anchors, newTab));

  @override
  void close() => closed++;

  @override
  void onShow(void Function(String url) callback) => _onShow = callback;

  void show(String url) => _onShow?.call(url);
}
